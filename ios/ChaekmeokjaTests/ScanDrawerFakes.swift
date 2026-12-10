import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 서랍 API 가짜. 서랍 묶음 만들기·목록·책 정하기를 기록한다.
final class FakeDrawerAPI: DrawerAPI, Sendable {
    private struct State {
        var items: [DrawerItem]
        var pageCount: Int?
        var drawerError: APIError?
        var drawerCount = 0
        var scanStarts: [String] = []
        var startResult: Result<ReadingSession, APIError>
        var setBookResult: Result<ReadingSession, APIError>?
        var startCount = 0
        var setBookCalls: [SetBookCall] = []
    }

    struct SetBookCall: Sendable, Equatable {
        let sessionId: String
        let bookId: String
    }

    private let state: Mutex<State>

    init(
        items: [DrawerItem] = [],
        startResult: Result<ReadingSession, APIError> = .success(
            ScanDrawerFixtures.session(id: "ses_drawer", bookId: nil)),
        setBookResult: Result<ReadingSession, APIError>? = nil,
        drawerError: APIError? = nil
    ) {
        var state = State(items: items, startResult: startResult, setBookResult: setBookResult)
        state.drawerError = drawerError
        self.state = Mutex(state)
    }

    var startCount: Int { state.withLock { $0.startCount } }
    /// `startScanSession`으로 받은 책 ID, 부른 순서.
    var scanStarts: [String] { state.withLock { $0.scanStarts } }
    /// `drawer()`를 부른 수.
    var drawerCount: Int { state.withLock { $0.drawerCount } }

    /// 다음 `drawer()`가 줄 목록. `pageCount`가 nil이면 목록의 사진 수 합.
    func setItems(_ items: [DrawerItem], pageCount: Int? = nil) {
        state.withLock {
            $0.items = items
            $0.pageCount = pageCount
        }
    }
    var setBookCalls: [SetBookCall] { state.withLock { $0.setBookCalls } }

    func startDrawerSession() async throws -> ReadingSession {
        try state.withLock { state in
            state.startCount += 1
            return state.startResult
        }.get()
    }

    func startScanSession(bookId: String) async throws -> ReadingSession {
        state.withLock { $0.scanStarts.append(bookId) }
        return ScanDrawerFixtures.session(id: "ses_scan", bookId: bookId, status: .open)
    }

    func drawer() async throws -> DrawerList {
        try state.withLock { state in
            state.drawerCount += 1
            if let error = state.drawerError { throw error }
            return DrawerList(
                items: state.items, pageCount: state.pageCount ?? state.items.reduce(0) { $0 + $1.photoCount })
        }
    }

    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        try state.withLock { state in
            state.setBookCalls.append(SetBookCall(sessionId: sessionId, bookId: bookId))
            return state.setBookResult ?? .success(ScanDrawerFixtures.session(id: sessionId, bookId: bookId))
        }.get()
    }
}

enum ScanDrawerFixtures {
    static func session(id: String, bookId: String?, status: SessionStatus = .reviewing) -> ReadingSession {
        ReadingSession(
            id: id, bookId: bookId, status: status, startedAt: UploadQueueFixtures.now,
            endedAt: UploadQueueFixtures.now, photoCount: 0)
    }

    static func item(_ sessionId: String, photos: Int) -> DrawerItem {
        DrawerItem(
            sessionId: sessionId, capturedAt: UploadQueueFixtures.now, photoCount: photos,
            photoIds: (0..<min(photos, 3)).map { "ph_\(sessionId)_\($0)" })
    }

    static func book(_ id: String) -> Book {
        Book(id: id, title: "책 \(id)", author: nil, highlightCount: 0)
    }

    static func photo() -> ProcessedPhoto {
        ProcessedPhoto(jpeg: UploadQueueFixtures.jpeg, pixelWidth: 1_000, pixelHeight: 800, blurScore: 0.9)
    }
}

/// 스캔 화면 모델과 그 가짜. 사진은 촬영을 거치지 않고 `add`로 넣는다.
@MainActor
final class ScanHarness {
    let directory = UploadQueueDirectory()
    let queue: UploadQueue
    let drawerAPI: FakeDrawerAPI
    let sessionAPI: FakeSessionReadingAPI
    private(set) var model: ScanModel!
    private(set) var finished: [String] = []
    /// 서랍 묶음에 넣고 책 없이 문장 고르기로 간 세션.
    private(set) var drawerFinished: [String] = []
    private(set) var cancelCount = 0
    /// 최근 읽는 책(서버 순서). 띠는 앞에서 3권만 받는다.
    var recentBooks: [Book] = (1...4).map { ScanDrawerFixtures.book("bk_\($0)") }
    private(set) var recentCalls = 0
    /// 받은 적 있는 책. [다른 책]에서 고른 책을 찾는다.
    var knownBooks: [Book] = [ScanDrawerFixtures.book("bk_9")]
    /// 등록을 기다린 세션. 비어 있지 않은 `registrationGate`가 있으면 열 때까지 기다린다.
    private(set) var uploadWaits: [String] = []
    var holdsUpload = false
    private var uploadResume: CheckedContinuation<Void, Never>?
    private var waitArrival: CheckedContinuation<Void, Never>?

    /// 완료가 올리기 기다림에 들어올 때까지 기다린다.
    func uploadWaitArrival() async {
        if !uploadWaits.isEmpty { return }
        await withCheckedContinuation { waitArrival = $0 }
    }

    /// 올리기 기다림을 끝낸다.
    func releaseUpload() {
        uploadResume?.resume()
        uploadResume = nil
    }

    init(drawerAPI: FakeDrawerAPI = FakeDrawerAPI()) {
        self.drawerAPI = drawerAPI
        self.sessionAPI = FakeSessionReadingAPI(end: [.success(ScanDrawerFixtures.session(id: "ses_any", bookId: nil))])
        self.queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: FakePhotoUploadAPI(),
            uploader: RecordingBackgroundUploader(),
            now: { UploadQueueFixtures.now }
        )
        model = ScanModel(
            makeCapture: { scan in
                CaptureModel(
                    sessionId: "",
                    camera: FakeCameraAccess(.authorized),
                    processor: ScriptedPhotoProcessor(scores: [0.9]),
                    photoLibrary: NoPhotoLibrary(),
                    uploadQueue: nil,
                    config: { nil },
                    photoCount: { [weak scan] in scan?.photoCount ?? 0 },
                    openURL: { _ in },
                    triggerUploads: {},
                    onConfirmed: {},
                    onClose: { [weak scan] in scan?.captureClosed() },
                    onEndReading: {},
                    photoSink: { [weak scan] photo in scan?.add(photo) }
                )
            },
            sessionAPI: sessionAPI,
            uploadQueue: queue,
            config: { nil },
            triggerUploads: {},
            now: { UploadQueueFixtures.now },
            onCancel: { [unowned self] in cancelCount += 1 },
            onFinished: { [unowned self] id in finished.append(id) },
            drawerAPI: drawerAPI,
            onDrawerFinished: { [unowned self] id in drawerFinished.append(id) },
            makeOtherBookPicker: { scan in
                BookPickerModel(
                    store: DataStore(booksAPI: FakeBookListAPI()),
                    sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_book")),
                    finishedBookCount: 0,
                    onPick: { [weak scan] id in scan?.bookPicked(id: id) }
                )
            },
            loadRecentBooks: { [unowned self] limit in
                recentCalls += 1
                return Array(recentBooks.prefix(limit))
            },
            book: { [unowned self] id in knownBooks.first { $0.id == id } },
            waitForUpload: { [unowned self] id in
                uploadWaits.append(id)
                waitArrival?.resume()
                waitArrival = nil
                if holdsUpload { await withCheckedContinuation { uploadResume = $0 } }
            }
        )
    }

    func tearDown() { directory.tearDown() }
}
