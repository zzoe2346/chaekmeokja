import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 독서 취소(SEO-181) 테스트가 쓰는 가짜와 도우미.

/// `POST /sessions/{id}/cancel` 가짜.
///
/// - 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 비어 있으면 500.
/// - `holdCancel(_:)`로 문을 걸면 호출을 기록한 뒤 문이 열릴 때까지 붙잡는다.
final class FakeSessionCancelAPI: SessionCancelAPI, Sendable {
    private struct State {
        var results: [Result<Void, APIError>]
        var calls: [String] = []
        var gate: UploadGate?
    }

    private let state: Mutex<State>

    init(_ results: Result<Void, APIError>...) {
        self.state = Mutex(State(results: results))
    }

    /// 받은 `POST /sessions/{id}/cancel`의 id, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    /// 결과를 뒤에 더한다.
    func script(_ results: Result<Void, APIError>...) {
        state.withLock { $0.results.append(contentsOf: results) }
    }

    /// 취소 호출을 이 문에 붙잡는다.
    func holdCancel(_ gate: UploadGate) {
        state.withLock { $0.gate = gate }
    }

    func cancelSession(id: String) async throws {
        let (result, gate) = state.withLock { state -> (Result<Void, APIError>, UploadGate?) in
            state.calls.append(id)
            if state.results.isEmpty { return (.failure(ReadingFixtures.noReply), state.gate) }
            let next = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (next, state.gate)
        }
        if let gate {
            await gate.wait()
        }
        try result.get()
    }
}

/// 백그라운드 PUT 가짜. `FakeBackgroundUploader`와 같고, `cancelUpload(key:)`를 기록하고 그 키를 멈춘다.
final class RecordingBackgroundUploader: BackgroundUploader, Sendable {
    private struct State {
        var starts: [String] = []
        var cancels: [String] = []
        var active: Set<String>
    }

    private let state: Mutex<State>

    /// `uploading`: 처음부터 시스템에서 돌고 있는 키(앱을 다시 연 경우).
    init(uploading: Set<String> = []) {
        self.state = Mutex(State(active: uploading))
    }

    /// PUT을 시작한 키, 시작한 순서대로.
    var starts: [String] {
        state.withLock { $0.starts }
    }

    /// 멈춘 키, 받은 순서대로.
    var cancels: [String] {
        state.withLock { $0.cancels }
    }

    /// 그 키의 PUT을 시스템에서 끝낸다.
    func finish(key: String) {
        _ = state.withLock { $0.active.remove(key) }
    }

    func startUpload(file: URL, to url: URL, headers: [String: String], key: String) async {
        state.withLock { state in
            state.starts.append(key)
            state.active.insert(key)
        }
    }

    func isUploading(key: String) async -> Bool {
        state.withLock { $0.active.contains(key) }
    }

    func cancelUpload(key: String) async {
        state.withLock { state in
            state.cancels.append(key)
            state.active.remove(key)
        }
    }
}

/// `onCancelled`로 받은 수.
@MainActor
final class ReadingCancelRecorder {
    private(set) var cancelledCount = 0

    func cancelled() {
        cancelledCount += 1
    }
}

/// 취소 API와 `onCancelled`를 넘긴 `ReadingModel` 하나와 그 가짜. 큐는 임시 폴더에 둔다.
@MainActor
struct ReadingCancelHarness {
    let model: ReadingModel
    let sessionAPI: FakeSessionReadingAPI
    let cancelAPI: FakeSessionCancelAPI
    let photoAPI: FakePhotoUploadAPI
    let uploader: RecordingBackgroundUploader
    let queue: UploadQueue
    let directory: UploadQueueDirectory
    let exits: ReadingExitRecorder
    let cancels: ReadingCancelRecorder

    init(
        serverPhotoCount: Int = 0,
        cancelAPI: FakeSessionCancelAPI,
        directory: UploadQueueDirectory,
        photoAPI: FakePhotoUploadAPI = FakePhotoUploadAPI(),
        uploader: RecordingBackgroundUploader = RecordingBackgroundUploader()
    ) {
        let sessionAPI = FakeSessionReadingAPI(
            session: [.success(ReadingFixtures.session(status: .open, photoCount: serverPhotoCount))])
        let bookDetailAPI = FakeBookDetailAPI(
            .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)))
        let queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: photoAPI,
            uploader: uploader,
            now: { UploadQueueFixtures.now }
        )
        let clock = CleanupClock(ReadingFixtures.afterStart(minutes: 1))
        let exits = ReadingExitRecorder()
        let cancels = ReadingCancelRecorder()
        self.sessionAPI = sessionAPI
        self.cancelAPI = cancelAPI
        self.photoAPI = photoAPI
        self.uploader = uploader
        self.queue = queue
        self.directory = directory
        self.exits = exits
        self.cancels = cancels
        self.model = ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: sessionAPI,
            store: DataStore(bookDetailAPI: bookDetailAPI),
            uploadQueue: queue,
            now: { clock.now },
            onRoute: { route in exits.route(route) },
            onNotFound: { exits.notFound() },
            cancelAPI: cancelAPI,
            onCancelled: { cancels.cancelled() }
        )
    }

    /// 큐에 사진 한 장을 넣는다. `staysCaptured`면 등록이 늘 연결 실패라 `captured`로 남는다.
    @discardableResult
    func enqueuePhoto(
        sessionId: String = ReadingFixtures.sessionId, shotOrder: Int = 1, staysCaptured: Bool = true
    ) async throws -> PhotoMeta {
        let meta = try await queue.enqueue(
            sessionId: sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: shotOrder, blurScore: 0.8)
        if staysCaptured {
            photoAPI.failRegister(key: meta.key, with: UploadQueueFixtures.offline)
        }
        return meta
    }

    /// 그 키의 사진 폴더.
    func folder(_ key: String) -> URL {
        directory.userDirectory().appendingPathComponent(key, isDirectory: true)
    }

    /// 같은 폴더로 큐를 새로 연다(앱 다시 열기). 디스크에 남은 것만 본다.
    func reopenedQueue() -> UploadQueue {
        UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: FakePhotoUploadAPI(),
            uploader: RecordingBackgroundUploader(),
            now: { UploadQueueFixtures.now }
        )
    }
}
