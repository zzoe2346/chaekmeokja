import APIClient
import Foundation
import Observation

/// 해보기 상세(S18) 화면 모델. 모양은 `v2-ActionDetail`, `v2-ActionDetailDeleted` 보드.
@MainActor
@Observable
final class ActionDetailModel {
    typealias Phase = LoadPhase

    /// "이 해보기가 나온 문장" 카드 하나.
    struct SourceCard: Equatable, Identifiable {
        let id: Int
        /// 문장. 지운 문장이면 "지운 문장".
        let text: String
        /// "책 제목, 132쪽", 쪽이 없으면 "책 제목".
        let label: String
        let isDeleted: Bool
        /// 지운 문장이면 누를 수 없다.
        var isSelectable: Bool { !isDeleted && highlightId != nil }
        fileprivate let highlightId: String?
    }

    let id: String
    /// 받은 단계. 받은 뒤 다른 화면(해보기 목록 등)이 이 해보기를 지우면 `phase`가 `.notFound`가 된다.
    private var loadPhase: Phase = .loading
    var phase: Phase { loadPhase == .loaded && store.isActionDeleted(id: id) ? .notFound : loadPhase }
    /// 해보기. `DataStore`에서 읽어, 목록에서 체크하거나 지우면 다시 받지 않고 바뀐다.
    private var action: Action? { store.action(id: id) }
    /// 한 번 받았는지. 목록이 이미 넣은 해보기가 있어도 처음 보일 때는 출처 문장까지 받는다.
    private var hasLoaded = false

    /// 해보기 고치기 시트가 열렸는지.
    private(set) var isEditing = false
    var editText = ""
    private(set) var isSaving = false
    /// 422면 서버 `message`, 연결 실패면 `ErrorText.offline`.
    private(set) var editError: String?

    private var isChangingStatus = false
    /// 상태 바꾸기 실패.
    private(set) var statusError: String?
    private(set) var isDeleting = false
    /// 삭제 실패. 상세에 그대로 남는다.
    private(set) var deleteError: String?

    private let store: DataStore
    private let contentMaxLength: Int?
    private let openRoute: @MainActor (AppRoute) -> Void
    private let onDeleted: @MainActor (String) -> Void
    /// 마지막으로 시작한 불러오기 번호. 늦게 온 앞 응답이 새 값을 덮지 않게 한다.
    private var loadNumber = 0
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// - Parameters:
    ///   - contentMaxLength: app-config `actionContentMaxLength`. nil이면 앱이 막지 않고 서버 422를 보인다.
    ///   - openRoute: 출처 문장을 누를 때. 부르는 쪽 스택에 S13을 쌓는다.
    ///   - onDeleted: 삭제가 204를 받았을 때. 앞 화면이 상세를 닫고 실행 취소 띠를 띄운다.
    init(
        id: String,
        store: DataStore,
        contentMaxLength: Int?,
        openRoute: @escaping @MainActor (AppRoute) -> Void,
        onDeleted: @escaping @MainActor (String) -> Void,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.id = id
        self.store = store
        self.contentMaxLength = contentMaxLength
        self.openRoute = openRoute
        self.onDeleted = onDeleted
        self.now = now
        self.timeZone = timeZone
        // 목록이 이미 넣은 해보기가 있으면 불러오는 중 없이 그것을 그리고, 출처 문장까지 조용히 다시 받는다.
        if store.action(id: id) != nil { loadPhase = .loaded }
    }

    // MARK: 보이는 값

    var header: String {
        action?.status == .done
            ? String(localized: .actionDetailHeaderDone) : String(localized: .actionDetailHeaderTodo)
    }

    var content: String { action?.content ?? "" }

    var dateText: String {
        guard let action else { return "" }
        let now = now()
        if action.status == .done, let doneAt = action.doneAt {
            return String(
                localized: .actionDetailDoneDate(RelativeDay.dayText(for: doneAt, now: now, timeZone: timeZone)))
        }
        return String(
            localized: .actionDetailSavedDate(RelativeDay.dayText(for: action.savedAt, now: now, timeZone: timeZone)))
    }

    /// 출처 문장 카드. 다른 화면에서 그 문장을 고치거나 지웠으면 `DataStore`의 값을 덧씌운다(다시 받지 않는다).
    var sourceCards: [SourceCard] {
        (action?.sources ?? []).map(overlaid).enumerated().map { index, source in
            let label =
                source.page.map { String(localized: .actionDetailSourceLabel(source.bookTitle, String($0))) }
                ?? source.bookTitle
            return SourceCard(
                id: index,
                text: source.deleted ? String(localized: .actionDetailDeletedSource) : (source.text ?? ""),
                label: label,
                isDeleted: source.deleted,
                highlightId: source.deleted ? nil : source.highlightId
            )
        }
    }

    private func overlaid(_ source: ActionSource) -> ActionSource {
        guard let highlightId = source.highlightId, !source.deleted else { return source }
        if store.isHighlightDeleted(id: highlightId) {
            return ActionSource(
                highlightId: nil, text: nil, page: source.page, bookTitle: source.bookTitle, deleted: true)
        }
        guard let stored = store.highlight(id: highlightId) else { return source }
        var source = source
        source.text = stored.text
        source.page = stored.page
        if let title = stored.book?.title { source.bookTitle = title }
        return source
    }

    var statusButtonTitle: String {
        action?.status == .done ? String(localized: .actionDetailMarkTodo) : String(localized: .actionDetailMarkDone)
    }

    /// 요청 중과 고치는 중에는 꺼진다(두 PATCH가 겹치지 않게).
    var isStatusButtonEnabled: Bool { phase == .loaded && !isChangingStatus && !isEditing }

    /// 더 보기 메뉴. 상태 바꾸기·지우기·고치기 저장 요청 중에는 꺼진다.
    var isMenuEnabled: Bool { phase == .loaded && !isChangingStatus && !isDeleting && !isSaving }

    var notFoundMessage: String? { phase == .notFound ? String(localized: .actionDetailNotFound) : nil }

    /// 앞뒤 공백을 지운 문구가 1자 이상, 상한 이하, 지금 문구와 다를 때.
    var canSaveEdit: Bool {
        guard isEditing, !isSaving, !isChangingStatus else { return false }
        let trimmed = trimmedEditText
        guard !trimmed.isEmpty, trimmed != content else { return false }
        if let contentMaxLength, trimmed.count > contentMaxLength { return false }
        return true
    }

    /// 칸 아래 `"<글자 수> / <최대>"`. 앞뒤 공백을 지운 `Character` 수. 상한을 받지 못했으면 nil.
    var editCounterText: String? {
        contentMaxLength.map { "\(trimmedEditText.count) / \($0)" }
    }

    /// 문구가 상한을 넘었는지. 글자 수를 경고색으로 보인다.
    var isEditOverLimit: Bool { contentMaxLength.map { trimmedEditText.count > $0 } ?? false }

    private var trimmedEditText: String { editText.trimmingCharacters(in: .whitespacesAndNewlines) }

    // MARK: 불러오기

    func onAppear() async {
        guard !hasLoaded else { return }
        await load(showsLoading: action == nil)
    }

    func retry() async {
        await load()
    }

    /// - Parameter showsLoading: false면 받는 동안 지금 내용을 두고, 연결 실패여도 지금 내용을 둔다.
    private func load(showsLoading: Bool = true) async {
        loadNumber += 1
        let number = loadNumber
        if showsLoading || action == nil { loadPhase = .loading }
        let hadAction = action != nil
        let result: Result<Action, any Error>
        do {
            // 받은 값은 `DataStore`가 넣는다. 404면 `DataStore`가 뺀다.
            result = .success(try await store.loadAction(id: id))
        } catch {
            result = .failure(error)
        }
        guard number == loadNumber else { return }
        switch result {
        case .success:
            hasLoaded = true
            loadPhase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            loadPhase = .notFound
        case .failure:
            if !showsLoading, hadAction, action != nil {
                loadPhase = .loaded
            } else {
                loadPhase = .failed
            }
        }
    }

    // MARK: 출처

    func selectSource(at index: Int) {
        let cards = sourceCards
        guard cards.indices.contains(index), let highlightId = cards[index].highlightId else { return }
        openRoute(.highlight(highlightId))
    }

    // MARK: 상태

    /// "해봤어요"가 성공한 횟수. 화면의 `.sensoryFeedback(.success, trigger:)`가 본다.
    private(set) var successFeedbackCount = 0

    /// "해봤어요" 또는 "해볼 것으로 되돌리기". 요청 중에는 꺼진다.
    func toggleStatus() async {
        guard let action, !isChangingStatus, !isEditing else { return }
        isChangingStatus = true
        statusError = nil
        defer { isChangingStatus = false }
        let target: ActionStatus = action.status == .done ? .todo : .done
        do {
            // 응답으로 `DataStore`를 고쳐 해보기 목록과 책 상세가 다시 받지 않고 새 상태를 보인다.
            _ = try await store.updateAction(id: id, content: nil, status: target)
            loadNumber += 1
            // "해봤어요"가 받아들여지면 화면이 success 햅틱을 낸다(SEO-228). 되돌리기와 실패는 내지 않는다.
            if target == .done { successFeedbackCount += 1 }
        } catch {
            statusError = ErrorText.message(for: error, failed: .change)
        }
    }

    // MARK: 고치기

    func startEditing() {
        guard phase == .loaded else { return }
        editText = content
        editError = nil
        isEditing = true
    }

    func cancelEditing() {
        isEditing = false
        editError = nil
    }

    func saveEdit() async {
        guard canSaveEdit else { return }
        let trimmed = trimmedEditText
        isSaving = true
        defer { isSaving = false }
        do {
            _ = try await store.updateAction(id: id, content: trimmed, status: nil)
            loadNumber += 1
            isEditing = false
            editError = nil
        } catch {
            editError = ErrorText.message(for: error, failed: .edit)
        }
    }

    // MARK: 삭제

    func delete() async {
        guard !isDeleting, !isEditing else { return }
        isDeleting = true
        defer { isDeleting = false }
        deleteError = nil
        do {
            // 204면 `DataStore`가 뺀다. 404도 빼고 던진다.
            try await store.deleteAction(id: id)
            onDeleted(id)
        } catch APIError.server(status: 404, _, _) {
            // 이미 없는 해보기. 되살릴 것이 없으니 띠 없이 "지운 해보기예요"만 보인다.
            loadPhase = .notFound
        } catch {
            deleteError = ErrorText.message(for: error, failed: .delete)
        }
    }
}
