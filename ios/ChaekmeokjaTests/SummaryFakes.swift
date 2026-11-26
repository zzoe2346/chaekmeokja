import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 독서 완료 요약(S11) 테스트가 쓰는 가짜와 도우미.

/// 여러 가짜가 함께 쓰는 호출 기록. 받은 요청을 `"GET /sessions/se_1"`처럼 받은 순서대로 남긴다.
final class SummaryCallLog: Sendable {
    private let entries = Mutex<[String]>([])

    var calls: [String] {
        entries.withLock { $0 }
    }

    func record(_ call: String) {
        entries.withLock { $0.append(call) }
    }

    /// `call`과 같은 기록의 수.
    func count(_ call: String) -> Int {
        calls.filter { $0 == call }.count
    }

    /// `call`이 처음 남은 자리. 없으면 nil.
    func index(of call: String) -> Int? {
        calls.firstIndex(of: call)
    }
}

/// `GET /sessions/{id}/summary` 가짜. 응답을 줄 세우고(문 `gate`도 됨), 받은 호출을 `log`와 `calls`에 남긴다.
final class SummaryFakeSummaryAPI: SessionSummaryAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<SessionSummary>
        var calls: [String] = []
    }

    private let state: Mutex<State>
    let log: SummaryCallLog

    init(log: SummaryCallLog, _ replies: [ActionReply<SessionSummary>]) {
        self.log = log
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    /// 받은 sessionId, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func script(_ replies: ActionReply<SessionSummary>...) {
        state.withLock { $0.replies.append(replies) }
    }

    func summary(sessionId: String) async throws -> SessionSummary {
        let reply = state.withLock { state -> ActionReply<SessionSummary> in
            state.calls.append(sessionId)
            return state.replies.next()
        }
        log.record("GET /sessions/\(sessionId)/summary")
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

/// `GET /sessions/{id}`·`POST /sessions/{id}/end` 가짜. 요약 화면은 불러오기만 쓴다. 끝내기는 언제나 500.
final class SummaryFakeSessionAPI: SessionReadingAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<ReadingSession>
        var calls: [String] = []
        var endCalls: [String] = []
    }

    private let state: Mutex<State>
    let log: SummaryCallLog

    init(log: SummaryCallLog, _ replies: [ActionReply<ReadingSession>]) {
        self.log = log
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    /// 받은 `GET /sessions/{id}`의 id, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    /// 받은 `POST /sessions/{id}/end`의 id, 받은 순서대로.
    var endCalls: [String] {
        state.withLock { $0.endCalls }
    }

    func script(_ replies: ActionReply<ReadingSession>...) {
        state.withLock { $0.replies.append(replies) }
    }

    func session(id: String) async throws -> ReadingSession {
        let reply = state.withLock { state -> ActionReply<ReadingSession> in
            state.calls.append(id)
            return state.replies.next()
        }
        log.record("GET /sessions/\(id)")
        await reply.gate?.wait()
        return try reply.result.get()
    }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        state.withLock { $0.endCalls.append(id) }
        log.record("POST /sessions/\(id)/end")
        throw SummaryFixtures.serverError
    }
}

/// `GET /books/{id}` 가짜. 응답을 줄 세우고, 받은 id를 `log`와 `calls`에 남긴다.
final class SummaryFakeBookDetailAPI: BookDetailAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<BookDetail>
        var calls: [String] = []
    }

    private let state: Mutex<State>
    let log: SummaryCallLog

    init(log: SummaryCallLog, _ replies: [ActionReply<BookDetail>]) {
        self.log = log
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    /// 받은 `GET /books/{id}`의 id, 받은 순서대로.
    var calls: [String] {
        state.withLock { $0.calls }
    }

    func script(_ replies: ActionReply<BookDetail>...) {
        state.withLock { $0.replies.append(replies) }
    }

    func bookDetail(id: String) async throws -> BookDetail {
        let reply = state.withLock { state -> ActionReply<BookDetail> in
            state.calls.append(id)
            return state.replies.next()
        }
        log.record("GET /books/\(id)")
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

enum SummaryFixtures {
    static let sessionId = "se_1"
    static let bookId = "bk_7"
    static let bookTitle = "요약 화면의 책"
    static let notFoundNotice = "독서를 찾지 못했어요"
    static let failedTitle = "요약을 불러오지 못했어요"

    static let notFound = ActionSuggestFixtures.notFound
    static let serverError = ActionSuggestFixtures.serverError
    static let offline = ActionSuggestFixtures.offline

    static func session(id: String = sessionId, bookId: String = bookId) -> ReadingSession {
        ReadingSession(
            id: id,
            bookId: bookId,
            status: .done,
            startedAt: ReadingFixtures.startedAt,
            endedAt: ReadingFixtures.tenOClock,
            photoCount: 4
        )
    }

    static func book(id: String = bookId, title: String = bookTitle) -> BookDetail {
        BookDetailFixtures.book(id: id, title: title)
    }

    static func summary(
        readSeconds: Int = 3480,
        photoCount: Int = 4,
        savedCount: Int = 3,
        actions: [SessionSummaryAction] = [],
        askNotification: Bool = false
    ) -> SessionSummary {
        ActionSuggestFixtures.summary(
            readSeconds: readSeconds,
            photoCount: photoCount,
            savedCount: savedCount,
            actions: actions,
            askNotification: askNotification
        )
    }

    static func savedAction(_ index: Int) -> SessionSummaryAction {
        ActionSuggestFixtures.savedAction(index)
    }
}

/// `SummaryModel` 하나와 그 가짜. 호출은 `log`, 닫기는 `closes`에 남는다.
@MainActor
struct SummaryHarness {
    let model: SummaryModel
    let log: SummaryCallLog
    let summaryAPI: SummaryFakeSummaryAPI
    let sessionAPI: SummaryFakeSessionAPI
    let bookDetailAPI: SummaryFakeBookDetailAPI
    let closes: ActionCloseRecorder

    init(
        summary: [ActionReply<SessionSummary>] = [.success(SummaryFixtures.summary())],
        session: [ActionReply<ReadingSession>] = [.success(SummaryFixtures.session())],
        book: [ActionReply<BookDetail>] = [.success(SummaryFixtures.book())],
        sessionId: String = SummaryFixtures.sessionId
    ) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let summaryAPI = SummaryFakeSummaryAPI(log: log, summary)
        let sessionAPI = SummaryFakeSessionAPI(log: log, session)
        let bookDetailAPI = SummaryFakeBookDetailAPI(log: log, book)
        self.log = log
        self.closes = closes
        self.summaryAPI = summaryAPI
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.model = SummaryModel(
            sessionId: sessionId,
            summaryAPI: summaryAPI,
            sessionAPI: sessionAPI,
            store: DataStore(bookDetailAPI: bookDetailAPI),
            onClose: { notice in closes.record(notice) }
        )
    }

    /// 요약 하나로 화면을 띄운다.
    static func loaded(_ summary: SessionSummary) async -> SummaryHarness {
        let harness = SummaryHarness(summary: [.success(summary)])
        await harness.model.onAppear()
        return harness
    }
}
