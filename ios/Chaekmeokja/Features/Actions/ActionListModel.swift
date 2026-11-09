import APIClient
import Foundation
import Observation

/// 해보기(S14) 화면 모델. 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해볼 것 첫 쪽을 탭이 보일 때마다 다시 부른다. 해본 것은 펼칠 때 처음 부른다.
/// 체크한 줄은 자리에 남고, 다시 불러올 때 옮겨 간다.
@MainActor
@Observable
final class ActionListModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 빈 상태와 불러오지 못함의 문구.
    struct Message: Equatable {
        let title: String
        let detail: String?
    }

    /// 목록 줄 하나.
    struct Row: Equatable, Identifiable {
        let id: String
        let content: String
        /// 첫 출처 문장을 “…”로 감싼 것. 지운 문장이면 "지운 문장", 출처가 없으면 nil.
        let sourceText: String?
        let bookTitle: String?
        /// 해볼 것은 `savedAt`, 해본 것은 `doneAt`의 상대 날짜.
        let dateText: String
        /// 체크와 취소선.
        let isDone: Bool
    }

    static let pageSize = 20

    private(set) var phase: Phase = .loading
    private var todoItems: [Action] = []
    private var todoCursor: String?
    private var doneItems: [Action] = []
    private var doneCursor: String?
    private var counts = ActionCounts(todo: 0, done: 0)
    private(set) var isDoneExpanded = false
    /// 아래 띠. 체크 실패 등.
    private(set) var bannerText: String?

    /// 요청 중인 줄. 그 줄의 체크를 다시 받지 않는다.
    private var pendingIDs: Set<String> = []
    private var isLoadingMore = false
    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답(첫 쪽, 다음 쪽)이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let actionsAPI: any ActionsAPI
    let bookId: String?
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// - Parameter bookId: 한 책의 해보기만. nil이면 모두.
    init(
        actionsAPI: any ActionsAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.actionsAPI = actionsAPI
        self.bookId = bookId
        self.now = now
        self.timeZone = timeZone
    }

    // MARK: 보이는 값

    var todoRows: [Row] { todoItems.map { row($0, dateOf: \.savedAt) } }

    /// 펼치기 전에는 비어 있다.
    var doneRows: [Row] {
        guard isDoneExpanded else { return [] }
        return doneItems.map { row($0, dateOf: { $0.doneAt ?? $0.savedAt }) }
    }

    var todoHeader: String { "해볼 것 \(counts.todo)" }
    var doneHeader: String { "해본 것 \(counts.done)" }

    var emptyState: Message? {
        guard phase == .loaded, counts.todo == 0, counts.done == 0 else { return nil }
        return Message(title: "아직 해볼 것이 없어요", detail: "독서를 마치면 남긴 문장으로 해볼 만한 것을 제안해 드려요")
    }

    var failure: Message? {
        guard phase == .failed else { return nil }
        return Message(title: "해보기를 불러오지 못했어요", detail: "잠시 뒤에 다시 해 주세요")
    }

    // MARK: 불러오기

    /// 탭이 보일 때마다.
    func appear() async {
        await reload()
    }

    /// 당겨서 새로 고침. 첫 쪽만 다시 부르고 펼침 상태는 둔다.
    func refresh() async {
        await reload()
    }

    /// "다시 해 보기".
    func retry() async {
        phase = .loading
        await reload()
    }

    /// 접힌 "해본 것"을 펼친다. 처음 펼칠 때 첫 쪽을 부른다.
    func expandDone() async {
        guard !isDoneExpanded else { return }
        isDoneExpanded = true
        await loadDoneFirstPage()
    }

    /// 접는다. 받은 해본 것은 그대로 둔다.
    func collapseDone() {
        isDoneExpanded = false
    }

    /// 줄이 보일 때. 끝 줄이면 다음 쪽을 부른다.
    func rowDidAppear(id: String) async {
        guard !isLoadingMore else { return }
        if id == todoItems.last?.id, let cursor = todoCursor {
            isLoadingMore = true
            defer { isLoadingMore = false }
            let number = loadNumber
            if let page = try? await actionsAPI.list(
                status: .todo, bookId: bookId, cursor: cursor, limit: Self.pageSize),
                number == loadNumber
            {
                todoItems += page.items
                todoCursor = page.nextCursor
            }
        } else if isDoneExpanded, id == doneItems.last?.id, let cursor = doneCursor {
            isLoadingMore = true
            defer { isLoadingMore = false }
            let number = loadNumber
            if let page = try? await actionsAPI.list(
                status: .done, bookId: bookId, cursor: cursor, limit: Self.pageSize),
                number == loadNumber
            {
                doneItems += page.items
                doneCursor = page.nextCursor
            }
        }
    }

    private func reload() async {
        loadNumber += 1
        let number = loadNumber
        let page: ActionPage
        do {
            page = try await actionsAPI.list(status: .todo, bookId: bookId, cursor: nil, limit: Self.pageSize)
        } catch {
            guard number == loadNumber else { return }
            if phase != .loaded { phase = .failed }
            return
        }
        guard number == loadNumber else { return }
        todoItems = page.items
        todoCursor = page.nextCursor
        counts = page.counts
        phase = .loaded
        if counts.todo == 0, counts.done > 0, !isDoneExpanded {
            isDoneExpanded = true
        }
        if isDoneExpanded {
            await loadDoneFirstPage()
        }
    }

    private func loadDoneFirstPage() async {
        let number = loadNumber
        do {
            let page = try await actionsAPI.list(status: .done, bookId: bookId, cursor: nil, limit: Self.pageSize)
            guard number == loadNumber else { return }
            doneItems = page.items
            doneCursor = page.nextCursor
            counts = page.counts
        } catch {
            guard number == loadNumber else { return }
            // 접어 두어 다시 펼치면 다시 부르게 한다.
            isDoneExpanded = false
            bannerText = "해보기를 불러오지 못했어요"
        }
    }

    // MARK: 체크

    /// 동그라미 체크. 지금 해본 것이면 해볼 것으로, 아니면 해본 것으로 바꾼다. 줄은 자리에 둔다.
    func toggle(id: String) async {
        guard !pendingIDs.contains(id), let current = action(id: id) else { return }
        pendingIDs.insert(id)
        defer { pendingIDs.remove(id) }
        let target: ActionStatus = current.status == .done ? .todo : .done
        do {
            let updated = try await actionsAPI.update(id: id, content: nil, status: target)
            setStatus(id: id, status: updated.status)
            bannerText = nil
        } catch {
            bannerText = "바꾸지 못했어요. 다시 해 주세요"
        }
    }

    private func action(id: String) -> Action? {
        todoItems.first { $0.id == id } ?? doneItems.first { $0.id == id }
    }

    private func setStatus(id: String, status: ActionStatus) {
        if let index = todoItems.firstIndex(where: { $0.id == id }) {
            todoItems[index].status = status
        }
        if let index = doneItems.firstIndex(where: { $0.id == id }) {
            doneItems[index].status = status
        }
    }

    private func row(_ action: Action, dateOf date: (Action) -> Date) -> Row {
        let source = action.sources.first
        let sourceText: String? =
            if let source {
                source.deleted ? "지운 문장" : source.text.map { "“\($0)”" }
            } else {
                nil
            }
        return Row(
            id: action.id,
            content: action.content,
            sourceText: sourceText,
            bookTitle: source?.bookTitle,
            dateText: RelativeDay.text(for: date(action), now: now(), timeZone: timeZone),
            isDone: action.status == .done
        )
    }
}

/// 해보기 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoActionsAPI: ActionsAPI {
    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        throw APIError.unexpected(status: 0)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }
}
