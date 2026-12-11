import APIClient
import Foundation
import OSLog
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

/// 카메라 입력·출력 붙이기. 진짜는 `CameraController`.
protocol CameraSetup: Sendable {
    /// 붙이지 못하면 false.
    func configure() async -> Bool
}

/// 기기 없이 늘 성공하는 값. 테스트와 미리 보기에서 쓴다. 화면은 `CaptureView`가 진짜 카메라로 바꾼다.
struct ReadyCameraSetup: CameraSetup {
    func configure() async -> Bool { true }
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
    /// `v2-Capture` 확인 카드 "잘 찍혔어요". "완료 / 다시 찍기 / 다음 쪽"을 고른다.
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
    /// 권한은 있는데 카메라 설정이 실패했다(CAP-01). 검은 화면 대신 "카메라를 켤 수 없어요".
    private(set) var isCameraUnavailable = false
    private(set) var card: CaptureCard?
    private(set) var cardBlurScore: Double?
    /// 떠 있는 카드의 사진. 화면 썸네일.
    private(set) var cardImage: Data?
    private(set) var showsPhotoLimit = false
    private(set) var isProcessing = false
    private(set) var message: String?
    /// 확인 카드의 사진을 눌러 연 원본 보기(CAP-09, `v2-CaptureOriginal`).
    private(set) var showsOriginal = false

    /// 찍은 직후 고르기 시트. 닫히면 nil.
    private(set) var pick: CapturePickModel?

    let sessionId: String
    /// 고르기 시트의 "다시 찍기"는 보통 촬영 안에서 한 장만 다시 찍기 모드가 된다(`retakesInline`).
    private(set) var mode: CaptureMode
    /// 위 띠 가운데에 보일 책 제목. 모르면 nil.
    let bookTitle: String?
    private let camera: any CameraAccess
    private var cameraSetup: any CameraSetup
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
    private let pickServices: CapturePickServices?
    /// 스캔(책 고르기 전 촬영)이면 확정한 사진을 큐 대신 여기에 넘긴다. 세션은 책을 고른 뒤에 만든다.
    private let photoSink: (@MainActor (ProcessedPhoto) -> Void)?
    /// 미리 정한 카메라 설정을 화면이 바꾸지 않게 한다(카메라 없는 시뮬레이터의 가짜 화면).
    private let keepsCameraSetup: Bool
    /// 고르기 시트에서 연 다시 찍기. 한 장을 확정하면 보통 촬영으로 돌아가 카메라에 남는다.
    private var retakesInline = false
    /// 방금 확정한 사진의 큐 키. 고르기 시트가 이 사진의 `photoId`를 기다린다.
    private var confirmedKey: String?

    private static let log = Logger(subsystem: "com.chaekmeokja.app", category: "capture")

    private var pending: ProcessedPhoto?
    /// 닫기를 이미 시작했다. 빠르게 두 번 눌러도 S05로 한 번만 간다.
    private var isClosing = false
    /// 떠 있던 사진을 큐에 쓰는 중. 카드는 먼저 지우므로, 이 동안 셔터와 위 닫기가 끼어들지 않게 본다.
    private var isSaving = false
    /// 저장 중에 위 닫기를 눌렀다. 저장이 끝나면 닫고, 실패하면 카드와 함께 남는다.
    private var closesAfterSave = false

    init(
        sessionId: String,
        mode: CaptureMode = .normal,
        bookTitle: String? = nil,
        camera: any CameraAccess,
        cameraSetup: any CameraSetup = ReadyCameraSetup(),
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
        onEndReading: @escaping @MainActor () async -> Void,
        pickServices: CapturePickServices? = nil,
        keepsCameraSetup: Bool = false,
        photoSink: (@MainActor (ProcessedPhoto) -> Void)? = nil
    ) {
        self.pickServices = pickServices
        self.photoSink = photoSink
        self.keepsCameraSetup = keepsCameraSetup
        self.sessionId = sessionId
        self.mode = mode
        self.bookTitle = bookTitle
        self.camera = camera
        self.cameraSetup = cameraSetup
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
        case .normal: String(localized: .captureHeaderPhotoCount(photoCount()))
        case .retake: String(localized: .captureHeaderRetake)
        }
    }

    /// 확인 카드 둘째 줄. 보통 모드는 이번 독서에서 몇 번째 사진인지, 다시 찍기 모드는 하는 일.
    var pendingDetail: String {
        switch mode {
        case .normal: String(localized: .capturePendingOrdinal(photoCount() + 1))
        case .retake: String(localized: .capturePendingRetake)
        }
    }

    /// "다음 쪽" 버튼. 다시 찍기 모드는 한 장만 찍으므로 없다(REV-08). 고르기 시트에서 연 다시 찍기는 카메라에 남으니 있다.
    var showsNextPage: Bool { mode == .normal || retakesInline }

    /// 확인 카드의 "이 쪽 문장 고르기" 줄. 보통 촬영의 확인 카드에만 있다(흐림 카드, 되짚어 보기의 다시 찍기에는 없다).
    var showsPickRow: Bool {
        card == .thumbnail && pickServices != nil && (mode == .normal || retakesInline)
    }

    /// 권한을 묻거나 카메라를 켜는 중. 화면은 이때도 닫기와 꺼진 셔터를 먼저 그린다.
    var isPreparingCamera: Bool { !isPreviewing && !isDenied && !isCameraUnavailable }

    /// 카드가 떠 있으면 셔터를 막는다. 카드와 다음 사진이 섞이지 않는다. 카메라를 켜는 중에도 막는다.
    var isShutterEnabled: Bool {
        card == nil && !isSaving && !isProcessing && !isDenied && !isCameraUnavailable && !showsPhotoLimit
            && !isPreparingCamera
    }

    /// 스캔(책 고르기 전 촬영)이다. 사진을 큐 대신 스캔에 넘긴다.
    var isScan: Bool { photoSink != nil }

    /// 독서는 "이번 독서에서는 N장까지 찍을 수 있어요", 스캔은 "한 번에 사진 N장까지 찍을 수 있어요".
    /// N은 app-config `maxPhotosPerSession`.
    var photoLimitText: String { isScan ? Self.scanPhotoLimitText(config()) : Self.photoLimitText(config()) }

    /// S05와 S06이 같은 문구를 쓴다.
    static func photoLimitText(_ config: AppConfig?) -> String {
        guard let limit = config?.maxPhotosPerSession else { return String(localized: .capturePhotoLimitNone) }
        return String(localized: .capturePhotoLimit(limit))
    }

    static func scanPhotoLimitText(_ config: AppConfig?) -> String {
        guard let limit = config?.maxPhotosPerSession else { return String(localized: .captureScanPhotoLimitNone) }
        return String(localized: .captureScanPhotoLimit(limit))
    }

    func onAppear() async {
        let allowed: Bool
        switch await camera.authorization() {
        case .authorized: allowed = true
        case .notDetermined: allowed = await camera.requestAccess()
        case .denied, .restricted: allowed = false
        }
        isDenied = !allowed
        guard allowed else {
            isPreviewing = false
            return
        }
        await setUpCamera()
    }

    /// 화면이 가진 진짜 카메라로 바꾼다. `onAppear()` 앞에 부른다.
    func useCameraSetup(_ setup: any CameraSetup) {
        guard !keepsCameraSetup else { return }
        cameraSetup = setup
    }

    /// "다시 해 보기": 카메라 설정을 한 번 더 한다.
    func retryCamera() async {
        guard isCameraUnavailable else { return }
        await setUpCamera()
    }

    private func setUpCamera() async {
        let ready = await cameraSetup.configure()
        isCameraUnavailable = !ready
        isPreviewing = ready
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
        if mode == .normal, let limit = config()?.maxPhotosPerSession, photoCount() >= limit {
            showsPhotoLimit = true
            return
        }
        let processed: ProcessedPhoto
        do {
            processed = try await processor.process(data)
        } catch {
            message = String(localized: .captureFailedRead)
            return
        }
        message = nil
        pending = processed
        cardImage = processed.jpeg
        cardBlurScore = processed.blurScore
        if let threshold = config()?.blurWarnBelow, processed.blurScore < threshold {
            card = .blur
        } else {
            card = .thumbnail
        }
    }

    /// "완료": 확인 카드의 사진을 저장하고 독서 화면(다시 찍기 모드는 S08)으로 간다.
    /// 시간이 지나도 저절로 저장하지 않는다.
    func saveAndFinish() async {
        guard card == .thumbnail else { return }
        guard await confirmPending() else { return }
        finish()
    }

    /// "다음 쪽": 저장하고 카메라에 남는다. 다시 찍기 모드는 한 장만 찍으므로 닫는다.
    /// 고르기 시트에서 연 다시 찍기는 보통 촬영으로 돌아가 남는다.
    func saveAndNext() async {
        guard card == .thumbnail else { return }
        guard await confirmPending() else { return }
        if retakesInline {
            endInlineRetake()
        } else if mode != .normal {
            finish()
        }
    }

    // MARK: 찍은 직후 고르기

    /// "이 쪽 문장 고르기": "다음 쪽"처럼 사진을 확정해 올리기 시작하고, 카메라 위에 고르기 시트를 띄운다.
    func pickSentences() async {
        guard showsPickRow, let pickServices else { return }
        let ordinalText: String =
            switch mode {
            case .normal: String(localized: .capturePendingOrdinal(photoCount() + 1))
            case .retake(_, let shotOrder): String(localized: .capturePendingOrdinal(shotOrder))
            }
        let image = cardImage
        confirmedKey = nil
        guard await confirmPending(), let key = confirmedKey else { return }
        if retakesInline { endInlineRetake() }
        pick = CapturePickModel(
            sessionId: sessionId, queueKey: key, ordinalText: ordinalText, image: image, services: pickServices,
            config: config, now: now)
    }

    /// "나중에 고르기"와 찾는 중의 "다음 쪽": 시트만 닫고 카메라에 남는다. 고른 것은 남기지 않는다.
    func pickLater() {
        pick = nil
    }

    /// "고르고 다음 쪽": 고른 것을 남기고 시트를 닫아 카메라로.
    func keepPicksAndNext() async {
        guard let pick else { return }
        await pick.save()
        self.pick = nil
    }

    /// "완료": 고른 것을 남기고 촬영을 끝낸다(확인 카드의 "완료"와 같은 곳으로 간다).
    func keepPicksAndFinish() async {
        guard let pick else { return }
        await pick.save()
        self.pick = nil
        finish()
    }

    /// 못 읽은 사진의 "다시 찍기": 시트를 닫고 그 사진을 다시 찍기 모드로 찍는다. 확정하면 보통 촬영으로 돌아온다.
    func retakeFromPick() {
        guard let pick, pick.phase == .unreadable, let photo = pick.photo else { return }
        self.pick = nil
        mode = .retake(replacesPhotoId: photo.photoId, shotOrder: photo.shotOrder)
        retakesInline = true
    }

    private func endInlineRetake() {
        retakesInline = false
        mode = .normal
    }

    func retake() {
        // 저장 중에는 무시한다. 저장이 실패하면 사진과 카드가 함께 돌아와야 한다.
        guard !isSaving else { return }
        clearCard()
    }

    /// 확인 카드가 떠 있을 때만 원본 보기를 연다.
    func openOriginal() {
        guard card == .thumbnail else { return }
        showsOriginal = true
    }

    /// 원본 보기만 닫고 확인 카드로 돌아간다.
    func closeOriginal() {
        showsOriginal = false
    }

    func useAnyway() async {
        guard card == .blur else { return }
        guard await confirmPending() else { return }
        finish()
    }

    /// 위 닫기(X 또는 "완료"). 확인 카드의 사진은 저장하고, 흐림 카드의 사진은 버린다.
    func close() async {
        guard !isClosing else { return }
        // 다른 버튼의 저장이 끝나기 전에 닫으면 실패했을 때 사진을 잃는다. 끝난 뒤에 닫는다.
        if isSaving {
            closesAfterSave = true
            return
        }
        // 확인 카드를 저장하지 못하면 닫지 않고 카드와 문구를 남긴다.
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

    /// 스캔 한도 알림의 "그만 찍기": 찍기를 마친다. "완료"와 같은 길로 넣을 곳에 넣고 문장 고르기로 간다.
    func stopCapturingFromLimit() async {
        showsPhotoLimit = false
        await close()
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
        // 카드만 먼저 지워 버튼이 두 번 저장하지 않게 한다. 사진과 원본 보기는 저장이 끝날 때까지 둔다.
        // 원본 보기를 내렸다가 실패해 다시 올리면 화면이 다시 뜨지 않을 수 있다.
        pending = nil
        card = nil
        isSaving = true
        defer { isSaving = false }
        if let photoSink {
            photoSink(photo)
            confirmedKey = UUID().uuidString.lowercased()
            clearCard()
            message = nil
            await onConfirmed()
            if closesAfterSave { finish() }
            return true
        }
        guard let uploadQueue else {
            // 큐 없는 미리 보기·가짜 화면. 고르기 시트가 기다릴 키만 만든다.
            confirmedKey = UUID().uuidString.lowercased()
            clearCard()
            return true
        }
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
            let meta = try await uploadQueue.enqueue(
                sessionId: sessionId,
                jpeg: photo.jpeg,
                shotOrder: shotOrder,
                blurScore: photo.blurScore,
                replacesPhotoId: replacesPhotoId,
                clientOcrLimits: config()?.clientOcrLimits
            )
            confirmedKey = meta.key
        } catch {
            // 사진 바이트와 경로가 든 오류 설명은 남기지 않는다.
            Self.log.error("사진을 저장하지 못함")
            message = String(localized: .captureFailedSave)
            pending = photo
            card = shownCard
            closesAfterSave = false
            return false
        }
        clearCard()
        message = nil
        triggerUploads()
        await onConfirmed()
        if closesAfterSave { finish() }
        return true
    }

    /// 카드가 사라지면 원본 보기도 닫는다. 저장이 실패하면 부르지 않아 원본 보기가 열린 채 남는다.
    private func clearCard() {
        showsOriginal = false
        pending = nil
        card = nil
        cardImage = nil
        cardBlurScore = nil
    }

    private func finish() {
        guard !isClosing else { return }
        isClosing = true
        onClose()
    }
}

extension CaptureModel: CustomStringConvertible {
    nonisolated var description: String { "CaptureModel" }
}
