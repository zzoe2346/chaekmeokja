import APIClient
import Foundation
import Observation

/// 독서 중 화면(S05, `v2-Reading`) 화면 모델. 나가는 길은 "독서 끝"뿐이다(SES-03).
@MainActor
@Observable
final class ReadingModel {
    private(set) var session: ReadingSession?
    private(set) var bookTitle: String?
    /// "사진 N장". 들어올 때 서버 `photoCount` + 큐의 등록 안 된 사진 수로 맞추고, 그 뒤는 앱에서 센다.
    private(set) var photoCountText: String?
    private(set) var isEnding = false
    private(set) var message: String?
    /// `photoCountText`의 숫자.
    private(set) var photoCount: Int?
    /// 떠 있는 촬영(S06). 닫히면 nil.
    private(set) var capture: CaptureModel?
    /// S05 위 `v2-PhotoLimit`(등록이 409 `PHOTO_LIMIT_REACHED`를 받음).
    private(set) var showsPhotoLimit = false
    /// 타이머 아래 첫 독서 팁(SES-02). 이 기기에서 사진을 큐에 넣은 적이 없으면 보인다.
    private(set) var showsFirstPhotoTip: Bool

    let sessionId: String
    private let sessionAPI: any SessionReadingAPI
    private let bookDetailAPI: any BookDetailAPI
    private let uploadQueue: UploadQueue?
    private let now: @MainActor () -> Date
    private let onRoute: @MainActor (SessionRoute) -> Void
    private let onNotFound: @MainActor () -> Void
    private let camera: any CameraAccess
    private let processor: any PhotoProcessing
    private let photoLibrary: any PhotoLibrarySaving
    private let config: @MainActor () -> AppConfig?
    private let openURL: @MainActor (URL) -> Void
    private let triggerUploads: @MainActor () -> Void
    private let firstPhotoStore: FirstPhotoStore
    /// 처음 누른 "독서 끝" 시각. 다시 보낼 때도 이 값(SES-03).
    private var endedAt: Date?

    init(
        sessionId: String,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        uploadQueue: UploadQueue?,
        now: @escaping @MainActor () -> Date = { Date() },
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        onNotFound: @escaping @MainActor () -> Void,
        camera: any CameraAccess = SystemCameraAccess(),
        processor: any PhotoProcessing = PhotoProcessor(detector: VisionDocumentDetector()),
        photoLibrary: any PhotoLibrarySaving = NoPhotoLibrary(),
        config: @escaping @MainActor () -> AppConfig? = { nil },
        openURL: @escaping @MainActor (URL) -> Void = { _ in },
        triggerUploads: @escaping @MainActor () -> Void = {},
        firstPhotoStore: FirstPhotoStore = FirstPhotoStore(defaults: .standard)
    ) {
        self.sessionId = sessionId
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.uploadQueue = uploadQueue
        self.now = now
        self.onRoute = onRoute
        self.onNotFound = onNotFound
        self.camera = camera
        self.processor = processor
        self.photoLibrary = photoLibrary
        self.config = config
        self.openURL = openURL
        self.triggerUploads = triggerUploads
        self.firstPhotoStore = firstPhotoStore
        self.showsFirstPhotoTip = !firstPhotoStore.hasTakenFirstPhoto
    }

    /// 들어올 때. 열린 세션이 아니면 갈 곳으로 보낸다.
    func onAppear() async {
        let loaded: ReadingSession
        do {
            loaded = try await sessionAPI.session(id: sessionId)
        } catch APIError.server(status: 404, _, _) {
            onNotFound()
            return
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
            return
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
            return
        }
        switch loaded.status {
        case .reviewing:
            onRoute(.review(sessionId: sessionId))
            return
        case .done:
            await routeAfterEnd(status: .done)
            return
        case .open:
            break
        }
        message = nil
        session = loaded
        _ = await uploadQueue?.alignShotOrder(sessionId: sessionId, serverPhotoCount: loaded.photoCount)
        await recountPhotos()
        await loadBookTitleIfMissing()
    }

    /// 앞으로 옴. 타이머는 `elapsedText`가 부를 때마다 시각으로 센다.
    /// 들어올 때 책 제목만 못 받았으면 여기서 다시 받는다(그 화면엔 "다시 해 보기"가 없다).
    func sceneBecameActive() async {
        await loadBookTitleIfMissing()
    }

    private func loadBookTitleIfMissing() async {
        guard bookTitle == nil, let session else { return }
        bookTitle = try? await bookDetailAPI.bookDetail(id: session.bookId).title
    }

    /// 촬영 확정 뒤(사진이 업로드 큐에 들어감). 서버를 다시 묻지 않고 앱에서 한 장 더한다.
    func photoAdded() async {
        firstPhotoStore.markFirstPhoto()
        showsFirstPhotoTip = false
        setPhotoCount((photoCount ?? 0) + 1)
    }

    /// "이번 독서에서는 N장까지 찍을 수 있어요". N은 app-config `maxPhotosPerSession`.
    var photoLimitText: String { CaptureModel.photoLimitText(config()) }

    /// 촬영 버튼. 보통 모드 S06을 띄운다.
    func openCamera() {
        guard capture == nil, session != nil else { return }
        capture = CaptureModel(
            sessionId: sessionId,
            bookTitle: bookTitle,
            camera: camera,
            processor: processor,
            photoLibrary: photoLibrary,
            uploadQueue: uploadQueue,
            config: config,
            photoCount: { [weak self] in self?.photoCount ?? 0 },
            now: now,
            openURL: openURL,
            triggerUploads: triggerUploads,
            onConfirmed: { [weak self] in await self?.photoAdded() },
            onClose: { [weak self] in self?.capture = nil },
            onEndReading: { [weak self] in await self?.endReading() }
        )
    }

    /// 큐가 한도로 사진을 지우면 `v2-PhotoLimit`. 뷰의 `.task`가 부르고, 화면이 사라지면 끝난다.
    func watchUploads() async {
        guard let uploadQueue else { return }
        for await droppedSessionId in await uploadQueue.photoLimitReached() where droppedSessionId == sessionId {
            // 한도로 지운 사진은 센 수에서 뺀다.
            setPhotoCount(max(0, (photoCount ?? 0) - 1))
            if let capture {
                capture.showPhotoLimit()
            } else {
                showsPhotoLimit = true
            }
        }
    }

    func dismissPhotoLimit() {
        showsPhotoLimit = false
    }

    /// `startedAt`부터 지금까지. 1시간 미만 `mm:ss`, 넘으면 `h:mm:ss`.
    var elapsedText: String? {
        guard let session else { return nil }
        let seconds = max(0, Int(now().timeIntervalSince(session.startedAt)))
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let rest = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: "%02d:%02d", minutes, rest)
    }

    /// "독서 끝"과 "다시 해 보기".
    func endReading() async {
        guard !isEnding else { return }
        isEnding = true
        defer { isEnding = false }
        var endedAt = self.endedAt ?? now()
        if let uploadQueue {
            endedAt = await uploadQueue.firstEndedAt(sessionId: sessionId, proposed: endedAt)
        }
        self.endedAt = endedAt
        message = nil
        do {
            let ended = try await sessionAPI.endSession(id: sessionId, endedAt: endedAt)
            await routeAfterEnd(status: ended.status)
        } catch APIError.server(status: 404, _, _) {
            onNotFound()
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
    }

    /// 독서 끝 뒤 갈 곳. 서버 상태와 기기 큐를 함께 본다(spec Decisions).
    private func routeAfterEnd(status: SessionStatus) async {
        let pending = await uploadQueue?.pendingCount(sessionId: sessionId) ?? 0
        if status == .reviewing || pending > 0 {
            onRoute(.review(sessionId: sessionId))
        } else {
            onRoute(.summary(sessionId: sessionId))
        }
    }

    private func recountPhotos() async {
        guard let session else { return }
        let unregistered = await uploadQueue?.unregisteredCount(sessionId: sessionId) ?? 0
        setPhotoCount(session.photoCount + unregistered)
    }

    private func setPhotoCount(_ count: Int) {
        photoCount = count
        photoCountText = "사진 \(count)장"
    }
}

extension ReadingModel: CustomStringConvertible {
    nonisolated var description: String { "ReadingModel" }
}
