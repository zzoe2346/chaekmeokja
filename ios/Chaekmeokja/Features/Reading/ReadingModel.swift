import APIClient
import DesignSystem
import Foundation
import Observation

/// 독서 중 화면(S05, `v2-Reading`) 화면 모델. 나가는 길은 "독서 끝"과 더 보기 메뉴의 "이 독서 취소"다.
@MainActor
@Observable
final class ReadingModel {
    private(set) var session: ReadingSession?
    private(set) var bookTitle: String?
    /// 위 표지에 덮을 표지 그림 주소(책 검색으로 넣은 책). 없으면 색 표지만 그린다.
    private(set) var bookCoverURL: URL?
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
    /// "이 독서 취소"의 확인 알림(찍은 사진이 있을 때만).
    private(set) var showsCancelConfirm = false
    /// `POST …/cancel`을 기다리는 중.
    private(set) var isCancelling = false
    /// 취소가 실패한 이유. 있으면 화면이 오류 알림을 띄운다.
    private(set) var cancelErrorMessage: String?

    let sessionId: String
    private let sessionAPI: any SessionReadingAPI
    private let store: DataStore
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
    private let cancelAPI: any SessionCancelAPI
    /// 독서 취소 뒤 세션 화면을 닫는다.
    private let onCancelled: @MainActor () -> Void
    /// 촬영 확인 카드의 "이 쪽 문장 고르기". 없으면 그 줄이 없다.
    private let pickServices: CapturePickServices?
    /// 처음 누른 "독서 끝" 시각. 다시 보낼 때도 이 값(SES-03).
    private var endedAt: Date?

    init(
        sessionId: String,
        sessionAPI: any SessionReadingAPI,
        store: DataStore,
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
        firstPhotoStore: FirstPhotoStore = FirstPhotoStore(defaults: .standard),
        cancelAPI: any SessionCancelAPI = NoSessionCancelAPI(),
        onCancelled: @escaping @MainActor () -> Void = {},
        pickServices: CapturePickServices? = nil
    ) {
        self.pickServices = pickServices
        self.sessionId = sessionId
        self.sessionAPI = sessionAPI
        self.store = store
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
        self.cancelAPI = cancelAPI
        self.onCancelled = onCancelled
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
        } catch {
            message = ErrorText.message(for: error)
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
        _ = await uploadQueue?.alignShotOrder(sessionId: sessionId, serverPhotoCount: loaded.photoCount)
        let unregistered = await uploadQueue?.unregisteredCount(sessionId: sessionId) ?? 0
        // 세션, 사진 수, 이미 받아 둔 책 제목을 한 번에 채운다. 나눠 채우면 줄이 생길 때마다 화면이 출렁인다.
        message = nil
        session = loaded
        setPhotoCount(loaded.photoCount + unregistered)
        if bookTitle == nil, let bookId = loaded.bookId, let cached = cachedBook(id: bookId) {
            bookTitle = cached.title
            bookCoverURL = cached.coverURL
        }
        await loadBookIfMissing()
    }

    /// 앞으로 옴. 타이머는 `elapsedText`가 부를 때마다 시각으로 센다.
    /// 들어올 때 책 제목만 못 받았으면 여기서 다시 받는다(그 화면엔 "다시 해 보기"가 없다).
    func sceneBecameActive() async {
        await loadBookIfMissing()
    }

    /// 홈·서재에서 이미 받아 둔 책. 없으면 nil.
    private func cachedBook(id: String) -> (title: String, coverURL: URL?)? {
        if let detail = store.bookDetail(id: id) { return (detail.title, detail.coverUrl) }
        if let book = store.book(id: id) { return (book.title, book.coverUrl) }
        return nil
    }

    /// 책 제목과 표지 그림 주소. 둘 다 `GET /books/{id}` 한 번에서 온다.
    private func loadBookIfMissing() async {
        guard bookTitle == nil, let bookId = session?.bookId else { return }
        guard let book = try? await store.loadBook(id: bookId) else { return }
        // 늦게 온 제목과 표지가 툭 튀어나오지 않게 한 번에 흐려지며 들어온다.
        DSMotion.perform {
            bookTitle = book.title
            bookCoverURL = book.coverUrl
        }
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
            onEndReading: { [weak self] in await self?.endReading() },
            pickServices: pickServices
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

    /// 위 책 표지 색 번호(세션 `bookId`). 세션을 받기 전에는 nil이라 표지 자리만 둔다.
    var bookPaletteIndex: Int? {
        session?.bookId.map { BookCoverPalette.index(for: $0) }
    }

    /// 가운데 시계 글자. 세션을 받기 전(불러오는 중, 실패)에는 "--:--".
    var timerText: String { elapsedText ?? "--:--" }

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
        guard !isEnding, !isCancelling else { return }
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
        } catch {
            message = ErrorText.message(for: error)
        }
    }

    // MARK: 독서 취소

    /// 더 보기 메뉴의 "이 독서 취소". 찍은 사진이 없으면 바로 취소하고, 있으면 확인 알림만 띄운다.
    func cancelTapped() async {
        guard !isCancelling, !isEnding else { return }
        if (photoCount ?? 0) > 0 {
            showsCancelConfirm = true
        } else {
            await cancelReading()
        }
    }

    /// "찍은 사진 n장도 함께 지워져요".
    var cancelConfirmMessage: String {
        String(localized: .readingCancelConfirmMessage(photoCount ?? 0))
    }

    /// 확인 알림의 "취소하고 지우기".
    func confirmCancel() async {
        showsCancelConfirm = false
        await cancelReading()
    }

    /// 확인 알림의 "계속 읽기". 알림만 닫는다.
    func keepReading() {
        showsCancelConfirm = false
    }

    func dismissCancelError() {
        cancelErrorMessage = nil
    }

    /// 서버에서 세션을 지우고, 기기 큐의 이 세션 사진도 지운 뒤 닫는다.
    /// 404는 이미 지워진 것(앞서 보낸 취소, 다른 기기)이라 성공과 같이 닫는다. 그래서 두 번 가도 결과는 하나다.
    private func cancelReading() async {
        guard !isCancelling, !isEnding else { return }
        isCancelling = true
        defer { isCancelling = false }
        cancelErrorMessage = nil
        do {
            try await cancelAPI.cancelSession(id: sessionId)
        } catch APIError.server(status: 404, _, _) {
            // 이미 지워졌다. 아래로 이어 간다.
        } catch {
            cancelErrorMessage = ErrorText.message(for: error)
            return
        }
        // 아직 등록하지 않은 사진은 서버가 모르니 앱이 지운다. 올리는 중인 PUT도 멈춘다.
        await uploadQueue?.removeSession(sessionId: sessionId)
        onCancelled()
    }

    /// 독서 끝 뒤 갈 곳. 서버 상태와 기기 큐를 함께 본다.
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
        photoCountText = String(localized: .readingPhotoCount(count))
    }
}

extension ReadingModel: CustomStringConvertible {
    nonisolated var description: String { "ReadingModel" }
}
