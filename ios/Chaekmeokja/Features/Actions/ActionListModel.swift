import APIClient
import Foundation
import Observation
import UIKit

/// 해보기(S14) 화면 모델. 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해볼 것 첫 쪽을 탭이 보일 때마다 다시 부른다. 해본 것은 펼칠 때 처음 부른다.
/// 체크한 줄은 자리에 남고, 다시 불러올 때 옮겨 간다.
@MainActor
@Observable
final class ActionListModel {
    typealias Phase = LoadPhase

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

        /// 출처가 사용자가 먹은 문장 본문인지(“…”로 감싼 것). "지운 문장" 안내는 아니다.
        var sourceIsSentence: Bool { sourceText?.hasPrefix("“") == true }
    }

    static let pageSize = 20

    private(set) var phase: Phase = .loading
    private var todoItems: [Action] = []
    private var todoCursor: String?
    private var doneItems: [Action] = []
    private var doneCursor: String?
    private var counts = ActionCounts(todo: 0, done: 0)
    private(set) var isDoneExpanded = false
    /// 이 화면이 놓인 스택. 해보기 탭은 제 스택을 갖는다.
    var path: [AppRoute] = []
    /// 탭 바 위 띠. 지운 뒤, 체크·지우기·되살리기 실패 뒤.
    private(set) var bannerText: String?
    /// 띠를 띄울 때마다 는다. 같은 글의 띠가 이어져도 화면이 VoiceOver로 다시 읽게 한다.
    private(set) var bannerSerial = 0
    /// 띠에 "실행 취소"가 있는지. 마지막에 지운 해보기 하나만 되살린다.
    var canUndo: Bool { undoTarget != nil }
    /// 실행 취소로 되살릴 해보기 `id`.
    private var undoTarget: String?
    private var bannerTask: Task<Void, Never>?

    /// 요청 중인 줄. 그 줄의 체크를 다시 받지 않는다.
    private var pendingIDs: Set<String> = []
    private var isLoadingMore = false
    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답(첫 쪽, 다음 쪽)이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let actionsAPI: any ActionsAPI
    /// 체크, 지우기, 되살리기가 성공한 뒤 다른 화면에 알린다(`AppModel.publish`). 화면이 넣는다.
    var onChange: @MainActor (DataChange) -> Void = { _ in }
    let bookId: String?
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone
    private let clock: any Clock<Duration>
    private let isVoiceOverRunning: @MainActor () -> Bool

    /// 실행 취소 띠를 보이는 시간. 화면 표시 시간이라 정책 값이 아니다.
    static let undoBannerDuration: Duration = .seconds(4)
    /// 실패 띠를 보이는 시간.
    static let failureBannerDuration: Duration = .seconds(2)

    /// - Parameters:
    ///   - bookId: 한 책의 해보기만. nil이면 모두.
    ///   - clock: 띠를 숨기는 시간을 잰다.
    ///   - isVoiceOverRunning: 켜져 있으면 실행 취소 띠를 저절로 숨기지 않는다(MY-09).
    init(
        actionsAPI: any ActionsAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        clock: any Clock<Duration> = ContinuousClock(),
        isVoiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }
    ) {
        self.actionsAPI = actionsAPI
        self.bookId = bookId
        self.now = now
        self.timeZone = timeZone
        self.clock = clock
        self.isVoiceOverRunning = isVoiceOverRunning
    }

    // MARK: 보이는 값

    var todoRows: [Row] { todoItems.map { row($0, dateOf: \.savedAt) } }

    /// 펼치기 전에는 비어 있다.
    var doneRows: [Row] {
        guard isDoneExpanded else { return [] }
        return doneItems.map { row($0, dateOf: { $0.doneAt ?? $0.savedAt }) }
    }

    var todoHeader: String { String(localized: .actionListTodoHeader(counts.todo)) }
    var doneHeader: String { String(localized: .actionListDoneHeader(counts.done)) }
    /// 해본 것 머리 오른쪽 숫자 "N개".
    var doneCountText: String { String(localized: .actionListDoneCount(counts.done)) }

    var emptyState: Message? {
        guard phase == .loaded, counts.todo == 0, counts.done == 0 else { return nil }
        return Message(title: "아직 해볼 것이 없어요", detail: String(localized: .actionListEmptyDetail))
    }

    var failure: Message? {
        guard phase == .failed else { return nil }
        return Message(title: String(localized: .actionListLoadFailed), detail: ErrorText.retryLater)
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

    /// 다른 화면이 해보기, 문장, 책을 바꿨다(`AppModel.publish`). 상태, 문구, 출처 문장, 개수가 바뀌었을 수 있어
    /// 첫 쪽을 다시 받는다. 체크나 지우기를 보내는 중이면 그 결과와 섞이지 않게 받지 않는다.
    func dataDidChange() async {
        guard phase == .loaded, pendingIDs.isEmpty else { return }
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
            showBanner(String(localized: .actionListLoadFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    // MARK: 체크

    /// 동그라미 체크. 지금 해본 것이면 해볼 것으로, 아니면 해본 것으로 바꾼다. 줄은 자리에 둔다.
    func toggle(id: String) async {
        guard !pendingIDs.contains(id), let current = action(id: id) else { return }
        pendingIDs.insert(id)
        defer { pendingIDs.remove(id) }
        let target: ActionStatus = current.status == .done ? .todo : .done
        // 앞서 시작한 다시 받기가 끝나 개수를 바꾼 뒤에 아래 `moveCount`가 한 번 더 옮기지 않게, 그 응답을 버린다.
        loadNumber += 1
        do {
            let updated = try await actionsAPI.update(id: id, content: nil, status: target)
            setStatus(id: id, status: updated.status)
            moveCount(from: current.status, to: updated.status)
            onChange(.action(id: id))
        } catch {
            showBanner(String(localized: .actionListToggleFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    // MARK: 이동

    /// 줄을 누름. S18을 쌓는다.
    func open(id: String) {
        path.append(.action(id))
    }

    /// S18의 삭제가 204를 받았다. 상세를 닫고 그 줄을 뺀 뒤 실행 취소 띠를 띄운다(DELETE는 상세가 이미 불렀다).
    func actionDeletedElsewhere(id: String) {
        if path.last == .action(id) {
            path.removeLast()
        }
        if let index = todoItems.firstIndex(where: { $0.id == id }) {
            todoItems.remove(at: index)
            counts.todo = max(0, counts.todo - 1)
        } else if let index = doneItems.firstIndex(where: { $0.id == id }) {
            doneItems.remove(at: index)
            counts.done = max(0, counts.done - 1)
        }
        showBanner(String(localized: .actionListDeleted), undo: id, for: Self.undoBannerDuration)
    }

    // MARK: 지우기와 실행 취소

    /// 밀어서 "지우기". 줄을 먼저 빼고, 실패하면 제자리로 돌린다.
    func delete(id: String) async {
        guard !pendingIDs.contains(id) else { return }
        let removed: Removed
        if let index = todoItems.firstIndex(where: { $0.id == id }) {
            removed = .todo(index, todoItems.remove(at: index))
            counts.todo = max(0, counts.todo - 1)
        } else if let index = doneItems.firstIndex(where: { $0.id == id }) {
            removed = .done(index, doneItems.remove(at: index))
            counts.done = max(0, counts.done - 1)
        } else {
            return
        }
        pendingIDs.insert(id)
        defer { pendingIDs.remove(id) }
        // 앞서 시작한 다시 받기가 늦게 와서 지운 줄을 되살리지 않게, 그 응답을 버린다.
        loadNumber += 1
        do {
            try await actionsAPI.deleteAction(id: id)
            showBanner(String(localized: .actionListDeleted), undo: id, for: Self.undoBannerDuration)
            onChange(.action(id: id))
        } catch APIError.server(status: 404, _, _) {
            // 이미 없는 해보기. 줄만 빼고 띠는 띄우지 않는다(앞 띠는 그대로).
        } catch {
            putBack(removed)
            showBanner(String(localized: .actionListDeleteFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    /// 띠의 "실행 취소". 되살리면 첫 쪽을 다시 불러 순서를 서버에 맡긴다.
    func undo() async {
        guard let id = undoTarget else { return }
        hideBanner()
        do {
            _ = try await actionsAPI.restoreAction(id: id)
            onChange(.action(id: id))
            await reload()
        } catch {
            showBanner(String(localized: .actionListRestoreFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    private enum Removed {
        case todo(Int, Action)
        case done(Int, Action)
    }

    /// 지우기 실패. 그 사이 다시 불러온 목록에 이미 있으면 넣지 않는다.
    private func putBack(_ removed: Removed) {
        switch removed {
        case .todo(let index, let action):
            guard !todoItems.contains(where: { $0.id == action.id }) else { return }
            todoItems.insert(action, at: min(index, todoItems.count))
            counts.todo += 1
        case .done(let index, let action):
            guard !doneItems.contains(where: { $0.id == action.id }) else { return }
            doneItems.insert(action, at: min(index, doneItems.count))
            counts.done += 1
        }
    }

    /// 띠의 "닫기"(VoiceOver가 켜졌을 때만 보임). 띠와 실행 취소 대상을 지운다.
    func dismissBanner() {
        hideBanner()
    }

    /// 띠를 하나만 둔다. 새 띠가 앞 띠와 그 실행 취소를 바꾼다.
    /// VoiceOver가 켜져 있으면 실행 취소 띠는 저절로 숨기지 않는다. 실패 띠는 늘 숨긴다.
    private func showBanner(_ text: String, undo: String?, for duration: Duration) {
        bannerTask?.cancel()
        bannerTask = nil
        bannerText = text
        bannerSerial += 1
        undoTarget = undo
        if undo != nil, isVoiceOverRunning() { return }
        let clock = clock
        bannerTask = Task { [weak self] in
            do {
                try await clock.sleep(for: duration)
            } catch {
                return
            }
            // 잠이 끝난 뒤 새 띠가 이 작업을 취소했으면 새 띠를 지우지 않는다.
            guard !Task.isCancelled else { return }
            self?.hideBanner()
        }
    }

    private func hideBanner() {
        bannerTask?.cancel()
        bannerTask = nil
        bannerText = nil
        undoTarget = nil
    }

    private func action(id: String) -> Action? {
        todoItems.first { $0.id == id } ?? doneItems.first { $0.id == id }
    }

    /// 체크한 줄은 자리에 두지만 머리말 숫자는 바로 옮긴다(QA8-05).
    private func moveCount(from old: ActionStatus, to new: ActionStatus) {
        guard old != new else { return }
        if new == .done {
            counts = ActionCounts(todo: max(0, counts.todo - 1), done: counts.done + 1)
        } else {
            counts = ActionCounts(todo: counts.todo + 1, done: max(0, counts.done - 1))
        }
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
                source.deleted ? String(localized: .actionListDeletedSource) : source.text.map { "“\($0)”" }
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
    func actionDetail(id: String) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        throw APIError.unexpected(status: 0)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }

    func deleteAction(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }

    func restoreAction(id: String) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }
}
