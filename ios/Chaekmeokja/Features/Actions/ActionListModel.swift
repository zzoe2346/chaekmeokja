import APIClient
import DesignSystem
import Foundation
import Observation
import UIKit

/// 해보기(S14) 화면 모델. 모양은 `v2-MyActions`, `v2-MyActionsEmpty`, `v2-LoadError` 보드.
///
/// 해볼 것 첫 쪽을 탭이 보일 때마다 다시 부른다. 해본 것은 펼칠 때 처음 부른다.
/// 체크한 줄은 자리에 남고, 다시 불러올 때 옮겨 간다. 체크와 머리말 숫자는 누른 순간 바뀌고, 실패하면 되돌린다.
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

        /// 출처가 사용자가 남긴 문장 본문인지(“…”로 감싼 것). "지운 문장" 안내는 아니다.
        var sourceIsSentence: Bool { sourceText?.hasPrefix("“") == true }
    }

    static let pageSize = 20

    private(set) var phase: Phase = .loading
    /// 해볼 것 줄의 해보기 ID. 값은 `DataStore`에서 읽어, 상세에서 상태를 바꾸거나 지우면 다시 받지 않고 바뀐다.
    private var todoIds: [String] = []
    private var todoCursor: String?
    private var doneIds: [String] = []
    private var doneCursor: String?
    private var todoItems: [Action] { todoIds.compactMap { store.action(id: $0) } }
    private var doneItems: [Action] { doneIds.compactMap { store.action(id: $0) } }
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
    /// 응답 전에 먼저 보이는 체크 상태. 누르는 순간 넣고, 응답이 오면 빼서 `DataStore` 값을 따른다(ADR 0039: 화면 모델 안에서만).
    private var optimisticStatus: [String: ActionStatus] = [:]
    /// 서버가 준 개수로 바꿀 때마다 는다. 체크 응답 전에 바뀌었으면 먼저 옮긴 숫자를 다시 고치지 않는다.
    private var countsVersion = 0
    /// 다음 쪽을 받는 중인 칸(해볼 것, 펼친 해본 것). 그 칸 끝 줄 자리에 작은 돌림표(SEO-231).
    private(set) var loadingMoreStatus: ActionStatus?
    /// 다음 쪽을 받는 중.
    var isLoadingMore: Bool { loadingMoreStatus != nil }

    /// 그 목록(해볼 것·해본 것)의 다음 쪽을 받는 중인지. 그 목록 끝에만 돌림표 줄을 둔다.
    func isLoadingMore(_ status: ActionStatus) -> Bool {
        loadingMoreStatus == status
    }

    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답(첫 쪽, 다음 쪽)이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let store: DataStore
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
        store: DataStore,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        clock: any Clock<Duration> = ContinuousClock(),
        isVoiceOverRunning: @escaping @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }
    ) {
        self.store = store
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

    /// 해본 것 칸의 펼침 줄 이름(SEO-252). 소제목 "해본 것" 아래, 접힘이면 "N개 보기", 펼침이면 "접기".
    var doneToggleText: String {
        isDoneExpanded ? String(localized: .actionListCollapse) : String(localized: .actionListDoneShow(counts.done))
    }
    /// 해본 것 펼침 줄을 VoiceOver가 읽는 값(SEO-228).
    var doneAccessibilityValue: String {
        isDoneExpanded ? Self.disclosureCopy.expanded : Self.disclosureCopy.collapsed
    }

    /// 펼침 줄을 VoiceOver가 읽는 문구.
    static var disclosureCopy: DSDisclosureRow.Copy {
        DSDisclosureRow.Copy(
            expanded: String(localized: .actionListExpanded), collapsed: String(localized: .actionListCollapsed))
    }

    var emptyState: Message? {
        guard phase == .loaded, counts.todo == 0, counts.done == 0 else { return nil }
        return Message(
            title: String(localized: .actionListEmptyTitle), detail: String(localized: .actionListEmptyDetail))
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

    /// 세션 화면이 닫혔다. 세션에서 고른 해보기가 생겼을 수 있어 첫 쪽과 개수를 다시 받는다.
    /// 체크나 지우기를 보내는 중이면 그 결과와 섞이지 않게 받지 않는다.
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
        // 받아 둔 줄이 있으면 바로 펼쳐지고, 처음이면 받은 줄이 따로 들어온다.
        DSMotion.perform { isDoneExpanded = true }
        await loadDoneFirstPage()
    }

    /// 접는다. 받은 해본 것은 그대로 둔다.
    func collapseDone() {
        DSMotion.perform { isDoneExpanded = false }
    }

    /// 줄이 보일 때. 끝 줄이면 다음 쪽을 부른다.
    func rowDidAppear(id: String) async {
        guard !isLoadingMore else { return }
        if id == todoIds.last, let cursor = todoCursor {
            loadingMoreStatus = .todo
            defer { loadingMoreStatus = nil }
            let number = loadNumber
            if let page = try? await store.loadActions(
                status: .todo, bookId: bookId, cursor: cursor, limit: Self.pageSize),
                number == loadNumber
            {
                todoIds += page.items.map(\.id)
                todoCursor = page.nextCursor
            }
        } else if isDoneExpanded, id == doneIds.last, let cursor = doneCursor {
            loadingMoreStatus = .done
            defer { loadingMoreStatus = nil }
            let number = loadNumber
            if let page = try? await store.loadActions(
                status: .done, bookId: bookId, cursor: cursor, limit: Self.pageSize),
                number == loadNumber
            {
                doneIds += page.items.map(\.id)
                doneCursor = page.nextCursor
            }
        }
    }

    private func reload() async {
        loadNumber += 1
        let number = loadNumber
        let page: ActionPage
        do {
            page = try await store.loadActions(status: .todo, bookId: bookId, cursor: nil, limit: Self.pageSize)
        } catch {
            guard number == loadNumber else { return }
            if phase != .loaded { phase = .failed }
            return
        }
        guard number == loadNumber else { return }
        let ids = page.items.map(\.id)
        let expands = page.counts.todo == 0 && page.counts.done > 0 && !isDoneExpanded
        countsVersion += 1
        // 다시 받은 값이 같으면 움직이지 않는다. 다르면 줄, 숫자, 빈 상태가 한 번에 움직인다.
        if ids != todoIds || page.counts != counts || phase != .loaded || expands {
            DSMotion.perform {
                todoIds = ids
                counts = page.counts
                phase = .loaded
                if expands { isDoneExpanded = true }
            }
        }
        todoCursor = page.nextCursor
        if isDoneExpanded {
            await loadDoneFirstPage()
        }
    }

    private func loadDoneFirstPage() async {
        let number = loadNumber
        do {
            let page = try await store.loadActions(status: .done, bookId: bookId, cursor: nil, limit: Self.pageSize)
            guard number == loadNumber else { return }
            let ids = page.items.map(\.id)
            countsVersion += 1
            // 다시 펼쳐 같은 쪽을 받으면 펼침 한 번만 움직인다.
            if ids != doneIds || page.counts != counts {
                DSMotion.perform {
                    doneIds = ids
                    counts = page.counts
                }
            }
            doneCursor = page.nextCursor
        } catch {
            guard number == loadNumber else { return }
            // 접어 두어 다시 펼치면 다시 부르게 한다.
            DSMotion.perform { isDoneExpanded = false }
            showBanner(String(localized: .actionListLoadFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    // MARK: 체크

    /// 동그라미 체크. 지금 해본 것이면 해볼 것으로, 아니면 해본 것으로 바꾼다. 줄은 자리에 둔다.
    /// 체크와 머리말 숫자는 누르는 순간 바뀐다. 실패하면 되돌리고 띠를 띄운다. 성공하면 그대로 둔다.
    /// 응답 전 같은 줄을 다시 누르면 `pendingIDs`가 막고, 서버도 상태를 정해 보내는 PATCH라 두 번 와도 결과가 같다(위험: 중복).
    func toggle(id: String) async {
        guard !pendingIDs.contains(id), let current = action(id: id) else { return }
        pendingIDs.insert(id)
        defer { pendingIDs.remove(id) }
        let target: ActionStatus = current.status == .done ? .todo : .done
        // 앞서 시작한 다시 받기가 끝나 개수를 바꾼 뒤에 아래 `moveCount`가 한 번 더 옮기지 않게, 그 응답을 버린다.
        loadNumber += 1
        let version = countsVersion
        DSMotion.perform(DSMotion.press) {
            optimisticStatus[id] = target
            moveCount(from: current.status, to: target)
        }
        do {
            // 응답으로 `DataStore`를 고친다. 줄은 자리에 두고 상태만 바뀐다.
            let updated = try await store.updateAction(id: id, content: nil, status: target)
            optimisticStatus[id] = nil
            // 서버가 다른 상태를 주었을 때만 다시 움직인다. 그 사이 서버 개수를 받았으면 숫자는 그 값을 따른다.
            if updated.status != target {
                DSMotion.perform(DSMotion.press) {
                    if version == countsVersion { moveCount(from: target, to: updated.status) }
                }
            }
        } catch {
            DSMotion.perform(DSMotion.press) {
                optimisticStatus[id] = nil
                if version == countsVersion { moveCount(from: target, to: current.status) }
            }
            showBanner(
                ErrorText.message(for: error, failed: .change), undo: nil, for: Self.failureBannerDuration)
        }
    }

    // MARK: 이동

    /// 윗줄 오른쪽 설정 버튼. 이 탭 경로에 서재와 같은 설정(S17)을 넣는다(SEO-252).
    func openSettings() {
        path.append(.settings)
    }

    /// 줄을 누름. S18을 쌓는다.
    func open(id: String) {
        path.append(.action(id))
    }

    /// S18의 삭제가 204를 받았다. 상세를 닫고 그 줄을 뺀 뒤 실행 취소 띠를 띄운다(DELETE는 상세가 이미 불렀다).
    func actionDeletedElsewhere(id: String) {
        if path.last == .action(id) {
            path.removeLast()
        }
        DSMotion.perform {
            if let index = todoIds.firstIndex(of: id) {
                todoIds.remove(at: index)
                counts.todo = max(0, counts.todo - 1)
            } else if let index = doneIds.firstIndex(of: id) {
                doneIds.remove(at: index)
                counts.done = max(0, counts.done - 1)
            }
        }
        showBanner(String(localized: .actionListDeleted), undo: id, for: Self.undoBannerDuration)
    }

    // MARK: 지우기와 실행 취소

    /// 밀어서 "지우기". 줄을 먼저 빼고, 실패하면 제자리로 돌린다.
    func delete(id: String) async {
        guard !pendingIDs.contains(id) else { return }
        // 줄 빠짐, 숫자, 마지막 줄을 지웠을 때의 빈 상태가 한 번에 움직인다.
        let removed: Removed? = DSMotion.perform {
            if let index = todoIds.firstIndex(of: id) {
                counts.todo = max(0, counts.todo - 1)
                return .todo(index, todoIds.remove(at: index))
            } else if let index = doneIds.firstIndex(of: id) {
                counts.done = max(0, counts.done - 1)
                return .done(index, doneIds.remove(at: index))
            }
            return nil
        }
        guard let removed else { return }
        pendingIDs.insert(id)
        defer { pendingIDs.remove(id) }
        // 앞서 시작한 다시 받기가 늦게 와서 지운 줄을 되살리지 않게, 그 응답을 버린다.
        loadNumber += 1
        do {
            // 204·404면 `DataStore`가 뺀다. 해보기 상세와 문장 상세에서도 빠진다.
            try await store.deleteAction(id: id)
            showBanner(String(localized: .actionListDeleted), undo: id, for: Self.undoBannerDuration)
        } catch APIError.server(status: 404, _, _) {
            // 이미 없는 해보기. 줄만 빼고 띠는 띄우지 않는다(앞 띠는 그대로).
        } catch {
            DSMotion.perform { putBack(removed) }
            showBanner(
                ErrorText.message(for: error, failed: .delete), undo: nil, for: Self.failureBannerDuration)
        }
    }

    /// 띠의 "실행 취소". 되살리면 첫 쪽을 다시 불러 순서를 서버에 맡긴다.
    func undo() async {
        guard let id = undoTarget else { return }
        hideBanner()
        do {
            // 응답으로 `DataStore`에 다시 넣는다. 띠를 먼저 숨겨 두 번 눌러도 한 번만 보낸다(위험: 중복).
            _ = try await store.restoreAction(id: id)
            await reload()
        } catch {
            showBanner(String(localized: .actionListRestoreFailed), undo: nil, for: Self.failureBannerDuration)
        }
    }

    private enum Removed {
        case todo(Int, String)
        case done(Int, String)
    }

    /// 지우기 실패. 그 사이 다시 불러온 목록에 이미 있으면 넣지 않는다.
    private func putBack(_ removed: Removed) {
        switch removed {
        case .todo(let index, let id):
            guard !todoIds.contains(id) else { return }
            todoIds.insert(id, at: min(index, todoIds.count))
            counts.todo += 1
        case .done(let index, let id):
            guard !doneIds.contains(id) else { return }
            doneIds.insert(id, at: min(index, doneIds.count))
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
        guard todoIds.contains(id) || doneIds.contains(id) else { return nil }
        return store.action(id: id)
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
            isDone: (optimisticStatus[action.id] ?? action.status) == .done
        )
    }
}
