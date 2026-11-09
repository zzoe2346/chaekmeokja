import APIClient
import Foundation
import Observation

/// 책 상세(S15) 화면 모델. 모양은 `v2-BookDetail`, `v2-LoadError` 보드.
///
/// 책, 문장 3줄, 해볼 것 3줄, 해본 것 3줄을 함께 부른다.
@MainActor
@Observable
final class BookDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        /// 책이 404. 지웠거나 없는 책이다.
        case notFound
        case failed
    }

    /// "독서 기록" 줄 하나.
    struct SessionRow: Equatable, Identifiable {
        let id: String
        /// "11월 7일", 해가 다르면 "2025년 12월 30일".
        let dateText: String
        /// "문장 N개"
        let highlightCountText: String
        /// 읽은 분(내림), 1분 미만은 "1분 미만".
        let readTimeText: String
    }

    /// "이 책의 문장" 줄 하나.
    struct HighlightRow: Equatable, Identifiable {
        let id: String
        let text: String
        /// "N쪽", 쪽이 없으면 nil.
        let pageText: String?
    }

    /// "이 책의 해보기" 줄 하나.
    struct ActionRow: Equatable, Identifiable {
        let id: String
        let content: String
        /// "해볼 것" 또는 "해본 것"
        let statusText: String
    }

    nonisolated static let previewCount = 3

    let id: String
    private(set) var phase: Phase = .loading
    private(set) var book: BookDetail?
    private var highlights: [Highlight] = []
    private var todoActions: [Action] = []
    private var doneActions: [Action] = []

    private let bookDetailAPI: any BookDetailAPI
    private let highlightsAPI: any HighlightsAPI
    private let actionsAPI: any ActionsAPI
    private let openRoute: @MainActor (AppRoute) -> Void
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// - Parameter openRoute: 문장·해보기 줄을 누를 때. 부르는 쪽 스택에 쌓는다.
    init(
        id: String,
        bookDetailAPI: any BookDetailAPI,
        highlightsAPI: any HighlightsAPI,
        actionsAPI: any ActionsAPI,
        openRoute: @escaping @MainActor (AppRoute) -> Void,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.id = id
        self.bookDetailAPI = bookDetailAPI
        self.highlightsAPI = highlightsAPI
        self.actionsAPI = actionsAPI
        self.openRoute = openRoute
        self.now = now
        self.timeZone = timeZone
    }

    // MARK: 보이는 값

    var title: String { book?.title ?? "" }

    /// 저자가 없으면 nil(줄을 그리지 않는다).
    var authorText: String? {
        guard let author = book?.author, !author.isEmpty else { return nil }
        return author
    }

    var statusChipText: String { book?.status == .finished ? "다 읽음" : "읽는 중" }

    var notFoundMessage: String? { phase == .notFound ? "이 책을 찾을 수 없어요" : nil }

    var failureMessage: String? { phase == .failed ? "책을 불러오지 못했어요" : nil }

    var showsSessions: Bool { !(book?.sessions.isEmpty ?? true) }

    var sessionRows: [SessionRow] {
        let now = now()
        return (book?.sessions ?? []).map { session in
            SessionRow(
                id: session.id,
                dateText: RelativeDay.dayText(for: session.startedAt, now: now, timeZone: timeZone),
                highlightCountText: "문장 \(session.highlightCount)개",
                readTimeText: Self.readTimeText(seconds: session.readSeconds)
            )
        }
    }

    /// 받은 세션보다 전체가 많으면 "최근 N번만 보여요".
    var sessionsLimitText: String? {
        guard let book, book.sessionTotal > book.sessions.count, !book.sessions.isEmpty else { return nil }
        return "최근 \(book.sessions.count)번만 보여요"
    }

    var showsHighlights: Bool { !highlightRows.isEmpty }

    var highlightRows: [HighlightRow] {
        highlights.prefix(Self.previewCount).map { highlight in
            HighlightRow(id: highlight.id, text: highlight.text, pageText: highlight.page.map { "\($0)쪽" })
        }
    }

    var allHighlightsText: String? {
        guard let book, book.highlightCount > highlightRows.count, showsHighlights else { return nil }
        return "문장 \(book.highlightCount)개 모두 보기"
    }

    var showsActions: Bool { !actionRows.isEmpty }

    /// 해볼 것 먼저, 그다음 해본 것, 합쳐 3줄.
    var actionRows: [ActionRow] {
        let todo = todoActions.map { ActionRow(id: $0.id, content: $0.content, statusText: "해볼 것") }
        let done = doneActions.map { ActionRow(id: $0.id, content: $0.content, statusText: "해본 것") }
        return Array((todo + done).prefix(Self.previewCount))
    }

    var allActionsText: String? {
        guard let book, book.actionCount > actionRows.count, showsActions else { return nil }
        return "해보기 \(book.actionCount)개 모두 보기"
    }

    /// 읽은 분은 내림한다. 59초를 "1분"으로 보이지 않는다.
    static func readTimeText(seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes < 1 ? "1분 미만" : "\(minutes)분"
    }

    // MARK: 불러오기

    func onAppear() async {
        guard book == nil else { return }
        await load()
    }

    func retry() async {
        await load()
    }

    /// 책을 고치거나 상태를 바꾼 뒤(단위 5) 등 다시 부를 때.
    func reload() async {
        await load()
    }

    /// S18에서 돌아옴. 해보기 칸만 다시 부른다.
    func returnedFromAction() async {
        await loadActions()
    }

    private func load() async {
        if book == nil { phase = .loading }
        let bookDetailAPI = bookDetailAPI
        let highlightsAPI = highlightsAPI
        let id = id
        async let detail = Self.fetch { try await bookDetailAPI.bookDetail(id: id) }
        async let highlights = try? highlightsAPI.list(
            bookId: id, query: nil, cursor: nil, limit: Self.previewCount)
        async let actions = Self.fetchActions(actionsAPI: actionsAPI, bookId: id)
        switch await detail {
        case .success(let book):
            self.book = book
            phase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            phase = .notFound
        case .failure:
            if book == nil { phase = .failed }
        }
        if let page = await highlights {
            self.highlights = page.items
        }
        apply(await actions)
    }

    private func loadActions() async {
        apply(await Self.fetchActions(actionsAPI: actionsAPI, bookId: id))
    }

    private func apply(_ actions: (todo: ActionPage?, done: ActionPage?)) {
        if let page = actions.todo { todoActions = page.items }
        if let page = actions.done { doneActions = page.items }
    }

    /// 해볼 것과 해본 것 3줄씩. `GET /actions`는 상태 하나만 받는다.
    private nonisolated static func fetchActions(
        actionsAPI: any ActionsAPI, bookId: String
    ) async -> (todo: ActionPage?, done: ActionPage?) {
        async let todo = try? actionsAPI.list(status: .todo, bookId: bookId, cursor: nil, limit: previewCount)
        async let done = try? actionsAPI.list(status: .done, bookId: bookId, cursor: nil, limit: previewCount)
        return (await todo, await done)
    }

    private nonisolated static func fetch<T: Sendable>(
        _ body: @Sendable () async throws -> T
    ) async -> Result<T, any Error> {
        do {
            return .success(try await body())
        } catch {
            return .failure(error)
        }
    }

    // MARK: 이동

    func selectHighlight(id: String) {
        openRoute(.highlight(id))
    }

    func selectAction(id: String) {
        openRoute(.action(id))
    }
}

/// 책 상세 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoBookDetailAPI: BookDetailAPI {
    func bookDetail(id: String) async throws -> BookDetail {
        throw APIError.unexpected(status: 0)
    }
}
