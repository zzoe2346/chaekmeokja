import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 독서 중(S05) 테스트가 쓰는 가짜와 도우미.

/// `GET /sessions/{id}`·`POST /sessions/{id}/end` 가짜.
///
/// - 불러오기·끝내기 모두 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 비어 있으면 500.
/// - `holdEnd(_:)`로 문을 걸면 끝내기 호출을 기록한 뒤 문이 열릴 때까지 붙잡는다.
final class FakeSessionReadingAPI: SessionReadingAPI, Sendable {
    struct EndCall: Sendable, Equatable {
        let id: String
        let endedAt: Date
    }

    private struct State {
        var sessionResults: [Result<ReadingSession, APIError>]
        var endResults: [Result<ReadingSession, APIError>]
        var sessionCalls: [String] = []
        var endCalls: [EndCall] = []
        var gate: UploadGate?
    }

    private let state: Mutex<State>

    init(
        session: [Result<ReadingSession, APIError>] = [.success(ReadingFixtures.session(status: .open))],
        end: [Result<ReadingSession, APIError>] = []
    ) {
        self.state = Mutex(State(sessionResults: session, endResults: end))
    }

    /// 받은 `GET /sessions/{id}`의 id, 받은 순서대로.
    var sessionCalls: [String] {
        state.withLock { $0.sessionCalls }
    }

    /// 받은 `POST /sessions/{id}/end`, 받은 순서대로.
    var endCalls: [EndCall] {
        state.withLock { $0.endCalls }
    }

    /// 끝내기 결과를 뒤에 더한다.
    func scriptEnd(_ results: Result<ReadingSession, APIError>...) {
        state.withLock { $0.endResults.append(contentsOf: results) }
    }

    /// 끝내기 호출을 이 문에 붙잡는다.
    func holdEnd(_ gate: UploadGate) {
        state.withLock { $0.gate = gate }
    }

    func session(id: String) async throws -> ReadingSession {
        let result = state.withLock { state -> Result<ReadingSession, APIError> in
            state.sessionCalls.append(id)
            return Self.next(&state.sessionResults)
        }
        return try result.get()
    }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        let (result, gate) = state.withLock { state -> (Result<ReadingSession, APIError>, UploadGate?) in
            state.endCalls.append(EndCall(id: id, endedAt: endedAt))
            return (Self.next(&state.endResults), state.gate)
        }
        if let gate {
            await gate.wait()
        }
        return try result.get()
    }

    private static func next(_ results: inout [Result<ReadingSession, APIError>]) -> Result<ReadingSession, APIError> {
        if results.isEmpty { return .failure(ReadingFixtures.noReply) }
        return results.count > 1 ? results.removeFirst() : results[0]
    }
}

/// `onRoute`·`onNotFound`로 받은 것.
@MainActor
final class ReadingExitRecorder {
    private(set) var routes: [SessionRoute] = []
    private(set) var notFoundCount = 0

    func route(_ route: SessionRoute) {
        routes.append(route)
    }

    func notFound() {
        notFoundCount += 1
    }
}

enum ReadingFixtures {
    static let sessionId = UploadQueueFixtures.sessionId
    static let bookTitle = "아주 작은 습관의 힘"
    static let startedAt = date("2026-11-09T09:30:00Z")
    static let tenOClock = date("2026-11-09T10:00:00Z")
    static let offline = APIError.network(.notConnectedToInternet)
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")
    static let noReply = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요")

    static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    /// `startedAt`에서 시·분·초만큼 지난 시각.
    static func afterStart(hours: Int = 0, minutes: Int = 0, seconds: Int = 0) -> Date {
        startedAt.addingTimeInterval(TimeInterval(hours * 3600 + minutes * 60 + seconds))
    }

    static func session(
        status: SessionStatus, photoCount: Int = 0, endedAt: Date? = nil
    ) -> ReadingSession {
        ReadingSession(
            id: sessionId,
            bookId: "bk_1",
            status: status,
            startedAt: startedAt,
            endedAt: endedAt ?? (status == .open ? nil : tenOClock),
            photoCount: photoCount
        )
    }
}

/// `ReadingModel` 하나와 그 가짜. 큐는 임시 폴더에 둔다(`directory`가 nil이면 큐 없음).
@MainActor
struct ReadingHarness {
    let model: ReadingModel
    let sessionAPI: FakeSessionReadingAPI
    let bookDetailAPI: FakeBookDetailAPI
    let clock: CleanupClock
    let exits: ReadingExitRecorder
    let upload: UploadQueueHarness?

    init(
        sessionAPI: FakeSessionReadingAPI = FakeSessionReadingAPI(),
        clock: CleanupClock = CleanupClock(ReadingFixtures.afterStart(minutes: 1)),
        upload: UploadQueueHarness? = nil
    ) {
        let bookDetailAPI = FakeBookDetailAPI(
            .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)))
        let exits = ReadingExitRecorder()
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.clock = clock
        self.exits = exits
        self.upload = upload
        self.model = ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: sessionAPI,
            store: DataStore(bookDetailAPI: bookDetailAPI),
            uploadQueue: upload?.queue,
            now: { clock.now },
            onRoute: { route in exits.route(route) },
            onNotFound: { exits.notFound() }
        )
    }

    /// 이 세션 큐에 아직 등록하지 않은 사진 한 장을 넣는다(서버를 부르지 않는다).
    func enqueuePhoto(sessionId: String = ReadingFixtures.sessionId, shotOrder: Int = 1) async throws {
        let queue = try requireQueue(upload)
        try await queue.queue.enqueue(
            sessionId: sessionId, jpeg: UploadQueueFixtures.jpeg, shotOrder: shotOrder, blurScore: 0.8)
    }
}

/// 큐가 없는 하네스에 사진을 넣으려 하면 던진다.
private func requireQueue(_ upload: UploadQueueHarness?) throws -> UploadQueueHarness {
    guard let upload else { throw CocoaError(.fileNoSuchFile) }
    return upload
}
