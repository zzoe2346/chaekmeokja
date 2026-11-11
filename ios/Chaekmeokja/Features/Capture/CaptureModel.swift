import APIClient
import Foundation
import Observation
import UIKit

enum CameraAuthorization: Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
}

/// 카메라 권한. 진짜는 `SystemCameraAccess`.
protocol CameraAccess: Sendable {
    func authorization() async -> CameraAuthorization
    /// 처음일 때 묻기. 허용하면 true.
    func requestAccess() async -> Bool
}

/// 전처리. 진짜는 `PhotoProcessor`.
protocol PhotoProcessing: Sendable {
    func process(_ data: Data) async throws -> ProcessedPhoto
}

extension PhotoProcessor: PhotoProcessing {}

/// 사진 보관함 저장. 앱은 부르지 않는다(P-CAP-05). 이 자리는 그것을 테스트로 보려고 둔다.
protocol PhotoLibrarySaving: Sendable {
    func save(_ jpeg: Data) async throws
}

/// 사진 보관함에 쓰지 않는 앱의 값.
struct NoPhotoLibrary: PhotoLibrarySaving {
    func save(_ jpeg: Data) async throws {}
}

enum CaptureMode: Sendable, Equatable {
    case normal
    /// 다시 찍기(REV-08). 한 장만 찍고, 한도를 보지 않는다.
    case retake(replacesPhotoId: String, shotOrder: Int)
}

enum CaptureCard: Sendable, Equatable {
    /// `v2-Capture` "저장할게요"
    case thumbnail
    /// `v2-CaptureBlur` "흐리게 찍혔어요"
    case blur
}

/// 촬영(S06) 화면 모델. 확정하기 전에는 서버를 부르지 않는다(CAP-02).
@MainActor
@Observable
final class CaptureModel {
    private(set) var isDenied = false
    private(set) var isPreviewing = false
    private(set) var card: CaptureCard?
    private(set) var cardBlurScore: Double?
    /// 떠 있는 카드의 사진. 화면 썸네일.
    private(set) var cardImage: Data?
    private(set) var showsPhotoLimit = false
    private(set) var isProcessing = false
    private(set) var message: String?

    let sessionId: String
    let mode: CaptureMode
    /// 위 띠 가운데에 보일 책 제목. 모르면 nil.
    let bookTitle: String?
    private let camera: any CameraAccess
    private let processor: any PhotoProcessing
    private let photoLibrary: any PhotoLibrarySaving
    private let uploadQueue: UploadQueue?
    private let config: @MainActor () -> AppConfig?
    private let photoCount: @MainActor () -> Int
    private let now: @MainActor () -> Date
    private let openURL: @MainActor (URL) -> Void
    private let triggerUploads: @MainActor () -> Void
    private let onConfirmed: @MainActor () async -> Void
    private let onClose: @MainActor () -> Void
    private let onEndReading: @MainActor () async -> Void

    private var pending: ProcessedPhoto?
    private var cardShownAt: Date?

    init(
        sessionId: String,
        mode: CaptureMode = .normal,
        bookTitle: String? = nil,
        camera: any CameraAccess,
        processor: any PhotoProcessing,
        photoLibrary: any PhotoLibrarySaving,
        uploadQueue: UploadQueue?,
        config: @escaping @MainActor () -> AppConfig?,
        photoCount: @escaping @MainActor () -> Int,
        now: @escaping @MainActor () -> Date = { Date() },
        openURL: @escaping @MainActor (URL) -> Void,
        triggerUploads: @escaping @MainActor () -> Void,
        onConfirmed: @escaping @MainActor () async -> Void,
        onClose: @escaping @MainActor () -> Void,
        onEndReading: @escaping @MainActor () async -> Void
    ) {
        self.sessionId = sessionId
        self.mode = mode
        self.bookTitle = bookTitle
        self.camera = camera
        self.processor = processor
        self.photoLibrary = photoLibrary
        self.uploadQueue = uploadQueue
        self.config = config
        self.photoCount = photoCount
        self.now = now
        self.openURL = openURL
        self.triggerUploads = triggerUploads
        self.onConfirmed = onConfirmed
        self.onClose = onClose
        self.onEndReading = onEndReading
    }

    /// 위 띠 가운데 아래 줄. 보통 모드는 이번 독서에서 찍은 사진 수, 다시 찍기 모드는 하는 일.
    var headerDetail: String {
        switch mode {
        case .normal: "이번 독서 사진 \(photoCount())장"
        case .retake: "이 쪽을 다시 찍어요"
        }
    }

    var isShutterEnabled: Bool {
        card != .blur && !isProcessing && !isDenied && !showsPhotoLimit
    }

    /// "이번 독서에서는 N장까지 찍을 수 있어요". N은 app-config `maxPhotosPerSession`.
    var photoLimitText: String { Self.photoLimitText(config()) }

    /// S05와 S06이 같은 문구를 쓴다.
    static func photoLimitText(_ config: AppConfig?) -> String {
        guard let limit = config?.maxPhotosPerSession else { return "이번 독서에서는 더 찍을 수 없어요" }
        return "이번 독서에서는 \(limit)장까지 찍을 수 있어요"
    }

    /// 썸네일 카드 진행 막대. 0~1.
    var thumbnailProgress: Double {
        guard card == .thumbnail, let cardShownAt else { return 0 }
        guard let seconds = config()?.thumbnailSeconds, seconds > 0 else { return 1 }
        return min(1, max(0, now().timeIntervalSince(cardShownAt) / seconds))
    }

    func onAppear() async {
        switch await camera.authorization() {
        case .authorized:
            grant(true)
        case .notDetermined:
            grant(await camera.requestAccess())
        case .denied, .restricted:
            grant(false)
        }
    }

    private func grant(_ allowed: Bool) {
        isDenied = !allowed
        isPreviewing = allowed
    }

    func openSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        openURL(url)
    }

    func shutter(_ data: Data) async {
        guard isShutterEnabled else { return }
        // 두 번 빠르게 눌러도 한 장씩. await 앞에서 켠다.
        isProcessing = true
        defer { isProcessing = false }
        // 카드가 떠 있으면 앞 사진을 바로 확정한다. 다시 찍기는 한 장만 찍으므로 거기서 끝낸다.
        if card == .thumbnail {
            guard await confirmPending() else { return }
            if mode != .normal {
                finish()
                return
            }
        }
        if mode == .normal, let limit = config()?.maxPhotosPerSession, photoCount() >= limit {
            showsPhotoLimit = true
            return
        }
        let processed: ProcessedPhoto
        do {
            processed = try await processor.process(data)
        } catch {
            message = "사진을 읽지 못했어요. 다시 찍어 주세요"
            return
        }
        message = nil
        pending = processed
        cardImage = processed.jpeg
        cardBlurScore = processed.blurScore
        cardShownAt = now()
        if let threshold = config()?.blurWarnBelow, processed.blurScore < threshold {
            card = .blur
        } else {
            card = .thumbnail
        }
    }

    func tick() async {
        guard card == .thumbnail, let cardShownAt else { return }
        let seconds = config()?.thumbnailSeconds ?? 0
        guard now().timeIntervalSince(cardShownAt) >= seconds else { return }
        guard await confirmPending() else { return }
        finish()
    }

    func retake() {
        clearCard()
    }

    func useAnyway() async {
        guard card == .blur else { return }
        guard await confirmPending() else { return }
        finish()
    }

    func close() async {
        // 썸네일을 저장하지 못하면 닫지 않고 카드와 문구를 남긴다.
        if card == .thumbnail, !(await confirmPending()) { return }
        clearCard()
        finish()
    }

    func dismissPhotoLimit() {
        showsPhotoLimit = false
    }

    func endReadingFromLimit() async {
        showsPhotoLimit = false
        finish()
        await onEndReading()
    }

    func showPhotoLimit() {
        showsPhotoLimit = true
    }

    // MARK: 확정

    /// 떠 있는 사진을 큐에 넣는다. 저장하지 못하면 카드를 되살리고 false(사진을 잃지 않게).
    @discardableResult
    private func confirmPending() async -> Bool {
        guard let photo = pending else { return true }
        let shownCard = card
        let shownAt = cardShownAt
        clearCard()
        guard let uploadQueue else { return true }
        let shotOrder: Int
        let replacesPhotoId: String?
        switch mode {
        case .normal:
            shotOrder = await uploadQueue.takeShotOrder(sessionId: sessionId)
            replacesPhotoId = nil
        case .retake(let photoId, let order):
            shotOrder = order
            replacesPhotoId = photoId
        }
        do {
            try await uploadQueue.enqueue(
                sessionId: sessionId,
                jpeg: photo.jpeg,
                shotOrder: shotOrder,
                blurScore: photo.blurScore,
                replacesPhotoId: replacesPhotoId,
                clientOcrLimits: config()?.clientOcrLimits
            )
        } catch {
            message = "사진을 저장하지 못했어요"
            pending = photo
            cardImage = photo.jpeg
            cardBlurScore = photo.blurScore
            card = shownCard
            // 썸네일은 시간을 처음부터 다시 재어 다시 시도한다.
            cardShownAt = shownCard == .thumbnail ? now() : shownAt
            return false
        }
        triggerUploads()
        await onConfirmed()
        return true
    }

    private func clearCard() {
        pending = nil
        card = nil
        cardImage = nil
        cardBlurScore = nil
        cardShownAt = nil
    }

    private func finish() {
        onClose()
    }
}

extension CaptureModel: CustomStringConvertible {
    nonisolated var description: String { "CaptureModel" }
}
