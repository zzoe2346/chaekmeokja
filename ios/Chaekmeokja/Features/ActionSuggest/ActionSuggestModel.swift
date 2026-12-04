import APIClient
import Foundation
import Observation

/// 해보기 제안(S10, `v2-Action`). 들어오면 제안과 요약을 함께 부른다.
@MainActor
@Observable
final class ActionSuggestModel {
    enum Phase: Equatable {
        /// 되짚어 보기에서 막 왔다. AI 제안을 받을지 먼저 묻는다. 받기 전에는 제안(LLM)을 부르지 않는다.
        case asking
        case loading
        case proposed
        /// 409 `SUGGESTION_IN_PROGRESS`. 저절로 다시 부르지 않는다.
        case inProgress
        /// 503 `ACTION_UNAVAILABLE`(`v2-ActionUnavailable`).
        case unavailable
        case failed
    }

    /// 제안 카드 하나.
    struct Card: Equatable, Identifiable {
        /// `suggestionId`.
        let id: String
        var content: String
        /// 근거 문장 글(따옴표 없이). 글이 없는 근거는 뺀다.
        let sourceTexts: [String]
        var isSelected: Bool
    }

    /// 날짜로 가르지 않는다. 어제 읽은 독서도 있다(QA13-15).
    static var title: String { String(localized: .actionSuggestTitle) }
    static var notFoundNotice: String { String(localized: .actionSuggestNotFoundNotice) }

    private(set) var phase: Phase = .loading
    private(set) var cards: [Card] = []
    /// "58분 읽고 문장 3개". 요약을 받지 못하면 nil.
    private(set) var headerText: String?
    /// 다시 제안받기 남은 횟수(`regenerationsLeft`).
    private(set) var regenerationsLeft = 0
    /// 화면 아래 띠(저장·다시 제안 실패).
    private(set) var banner: String?
    /// 요청 하나(제안·저장·넘기기)가 도는 중. 그동안 고르기·고치기·버튼을 끈다. (위험: 중복)
    private(set) var isBusy = false
    /// 고치기 시트가 열린 카드.
    private(set) var editingCardId: String?
    private(set) var editText = ""

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let suggestionAPI: any ActionSuggestionAPI
    @ObservationIgnored private let summaryAPI: any SessionSummaryAPI
    @ObservationIgnored private let onRoute: @MainActor (SessionRoute) -> Void
    @ObservationIgnored private let onClose: @MainActor (_ notice: String?) -> Void
    @ObservationIgnored private let config: @MainActor () -> AppConfig?
    /// 카드마다 LLM이 준 문구. 고친 문구가 이것과 같으면 finish에 `content`를 보내지 않는다.
    @ObservationIgnored private var originalContents: [String: String] = [:]
    /// 마지막으로 보낸 finish 본문과 그 키. 같은 본문 다시 보내기는 같은 키, 바뀌면 새 키. (위험: 중복)
    @ObservationIgnored private var lastFinish: (accept: [ActionAccept], key: String)?
    /// finish가 201을 받았다.
    @ObservationIgnored private var didFinish = false
    /// 화면이 다시 나타나도(`.task`가 다시 돌아도) 다시 부르지 않는다. 고른 것을 잃지 않게 한다.
    @ObservationIgnored private var didAppear = false
    /// 들어오자마자 제안을 부르지 않고 먼저 묻는다(되짚어 보기 마치기 뒤). 서재 "이어서 하기"는 이미 받은 제안이라 묻지 않는다.
    @ObservationIgnored private let asksFirst: Bool

    init(
        sessionId: String,
        suggestionAPI: any ActionSuggestionAPI,
        summaryAPI: any SessionSummaryAPI,
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        onClose: @escaping @MainActor (_ notice: String?) -> Void,
        config: @escaping @MainActor () -> AppConfig? = { nil },
        asksFirst: Bool = false
    ) {
        self.asksFirst = asksFirst
        if asksFirst { phase = .asking }
        self.sessionId = sessionId
        self.suggestionAPI = suggestionAPI
        self.summaryAPI = summaryAPI
        self.onRoute = onRoute
        self.onClose = onClose
        self.config = config
    }

    // MARK: 보이는 값

    /// 화면 맨 위 제목. 제안을 만들지 못했으면 그 사실을 말한다.
    var screenTitle: String {
        switch phase {
        case .asking: String(localized: .actionSuggestAskTitle)
        case .unavailable: String(localized: .actionSuggestUnavailableTitle)
        case .loading, .proposed, .inProgress, .failed: Self.title
        }
    }

    /// 제목 위 "AI 제안" 꼬리표. 제안을 만들지 못했을 때는 두지 않는다.
    var showsAIBadge: Bool { phase != .unavailable && phase != .failed }

    var statusTitle: String? {
        switch phase {
        case .loading, .inProgress: String(localized: .actionSuggestStatusMaking)
        case .unavailable: String(localized: .actionSuggestStatusUnavailable)
        case .failed: String(localized: .actionSuggestStatusFailed)
        case .proposed, .asking: nil
        }
    }

    /// 503 안내 아래 줄.
    var statusDetail: String? {
        phase == .unavailable ? String(localized: .actionSuggestStatusUnavailableDetail) : nil
    }

    var selectedCount: Int { cards.filter(\.isSelected).count }

    var isSaveEnabled: Bool { phase == .proposed && selectedCount > 0 && !isBusy }

    /// "2개 저장". 0개면 "저장"(꺼짐).
    var saveTitle: String {
        selectedCount > 0
            ? String(localized: .actionSuggestSaveCount(selectedCount)) : String(localized: .actionSuggestSave)
    }

    private var contentMaxLength: Int? { config()?.actionContentMaxLength }

    /// 다시 제안이 남았는지. 남았으면 횟수를 버튼 바로 아래, 다 썼으면 한도 안내를 버튼 줄 아래에 둔다.
    var hasRegenerationsLeft: Bool { regenerationsLeft > 0 }

    /// 다시 제안받기 아래 안내. 남았으면 버튼 바로 아래 작은 횟수(QA10-04), 다 쓰면 한도 안내(`v2-ActionRegenUsed`).
    var regenerationText: String {
        if regenerationsLeft > 0 {
            return String(localized: .actionSuggestRegenerationsLeft(regenerationsLeft))
        }
        guard let max = config()?.maxRegenerations else { return String(localized: .actionSuggestRegenerationsUsed) }
        return String(localized: .actionSuggestRegenerationsLimit(max))
    }

    /// 남은 횟수가 있고, 바꿀(고르지 않은) 카드가 있고, 도는 요청이 없을 때.
    var isRegenerateEnabled: Bool {
        phase == .proposed && regenerationsLeft > 0 && selectedCount < cards.count && !isBusy
    }

    /// "5 / 200". 최대를 받지 못했으면 글자 수만.
    var editCounterText: String {
        guard let max = contentMaxLength else { return "\(editText.count)" }
        return "\(editText.count) / \(max)"
    }

    var isEditDoneEnabled: Bool {
        !editText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    // MARK: 불러오기

    /// 화면이 뜰 때. 제안(POST)과 요약을 함께 부르고 둘 다 끝나면 돌아온다.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        guard !asksFirst else {
            await loadHeader()
            return
        }
        async let header: Void = loadHeader()
        await loadSuggestions()
        await header
    }

    /// 묻는 화면의 "제안 받기". 이때 처음 제안(LLM)을 부른다.
    func acceptSuggestions() async {
        guard phase == .asking else { return }
        await loadSuggestions()
    }

    /// "다시 해 보기". 부제를 못 받았으면 함께 다시 받는다(제안과 같이 실패했을 수 있다).
    func retry() async {
        guard headerText == nil else {
            await loadSuggestions()
            return
        }
        async let header: Void = loadHeader()
        await loadSuggestions()
        await header
    }

    private func loadHeader() async {
        guard let summary = try? await summaryAPI.summary(sessionId: sessionId) else { return }
        headerText = String(
            localized: .actionSuggestHeader(ReadTime.text(seconds: summary.readSeconds), summary.savedCount))
    }

    private func loadSuggestions() async {
        // 두 번 누른 "다시 해 보기"가 LLM을 두 번 부르지 않게 한다. (위험: 자원소모)
        guard !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        phase = .loading
        banner = nil
        do {
            let result = try await suggestionAPI.suggestions(sessionId: sessionId)
            switch result.status {
            case .finished:
                onRoute(.summary(sessionId: sessionId))
            case .proposed:
                show(result)
            }
        } catch let error as APIError {
            handleLoadError(error)
        } catch {
            phase = .failed
        }
    }

    private func show(_ result: ActionSuggestions) {
        originalContents = Dictionary(
            result.suggestions.map { ($0.suggestionId, $0.content) }, uniquingKeysWith: { first, _ in first })
        lastFinish = nil
        regenerationsLeft = result.regenerationsLeft
        cards = result.suggestions.map { suggestion in
            Card(
                id: suggestion.suggestionId, content: suggestion.content,
                sourceTexts: suggestion.sources.compactMap(\.text), isSelected: false)
        }
        phase = .proposed
    }

    private func handleLoadError(_ error: APIError) {
        guard case .server(let status, _, _) = error else {
            phase = .failed
            return
        }
        switch (status, ServerErrorCode(error)) {
        case (404, _):
            onClose(Self.notFoundNotice)
        case (409, .noHighlights):
            onRoute(.summary(sessionId: sessionId))
        case (409, .invalidState):
            onRoute(.review(sessionId: sessionId))
        case (409, .suggestionInProgress):
            phase = .inProgress
        case (503, .actionUnavailable):
            phase = .unavailable
        default:
            phase = .failed
        }
    }

    // MARK: 나가기

    /// 닫기(X). 묻지 않고 서재로 간다(ACT-07). 서버 상태는 그대로라 "이어서 하기"에 남는다.
    func close() {
        onClose(nil)
    }

    /// "건너뛰기". 묻는 화면이거나 첫 제안을 만들지 못했으면 finish 없이 요약으로 간다(상태가 `none`이라 finish는 409).
    /// 제안을 받지 않은 독서는 서재 "이어서 하기"에 남지 않는다(고르다 만 제안이 없다).
    /// 제안이 있으면 `finish {accept: []}`.
    func skip() async {
        switch phase {
        case .asking, .unavailable:
            onRoute(.summary(sessionId: sessionId))
        case .proposed:
            await finish(accept: [])
        case .loading, .inProgress, .failed:
            break
        }
    }

    // MARK: 고르기와 저장

    /// 카드 누름. 고름과 풂이 바뀐다.
    func toggle(_ cardId: String) {
        guard !isBusy, let index = cards.firstIndex(where: { $0.id == cardId }) else { return }
        cards[index].isSelected.toggle()
    }

    /// "N개 저장". 고른 것을 카드 순(slot 순)으로, 고친 문구만 `content`로 보낸다.
    func save() async {
        guard isSaveEnabled else { return }
        let accept = cards.filter(\.isSelected).map { card in
            ActionAccept(
                suggestionId: card.id, content: card.content == originalContents[card.id] ? nil : card.content)
        }
        await finish(accept: accept)
    }

    private func finish(accept: [ActionAccept]) async {
        guard phase == .proposed, !isBusy, !didFinish else { return }
        isBusy = true
        defer { isBusy = false }
        banner = nil
        let key = finishKey(for: accept)
        do {
            _ = try await suggestionAPI.finish(sessionId: sessionId, accept: accept, idempotencyKey: key)
            // 화면이 바뀌기 전에 다시 눌러도 finish를 또 보내지 않는다.
            didFinish = true
            onRoute(.summary(sessionId: sessionId))
        } catch {
            await handleFinishError(APIError.from(error))
        }
    }

    /// 같은 본문이면 지난 키, 바뀌었으면 새 키.
    private func finishKey(for accept: [ActionAccept]) -> String {
        if let lastFinish, lastFinish.accept == accept { return lastFinish.key }
        let key = UUID().uuidString.lowercased()
        lastFinish = (accept, key)
        return key
    }

    private func handleFinishError(_ error: APIError) async {
        guard case .server(let status, _, _) = error else {
            banner = Self.saveFailedBanner
            return
        }
        switch (status, ServerErrorCode(error)) {
        case (404, _):
            onClose(Self.notFoundNotice)
        case (422, .validationFailed):
            // 다른 기기에서 바뀐 제안 등. 제안을 다시 불러오고 고름은 지운다.
            isBusy = false
            await loadSuggestions()
        case (409, .suggestionInProgress):
            banner = ErrorText.message(for: error, on: .actionSuggest)
        default:
            banner = Self.saveFailedBanner
        }
    }

    static let saveFailedBanner = ErrorText.failed(.save)

    // MARK: 다시 제안

    /// "다시 제안받기". 고른 카드는 남기고(고친 문구 그대로) 고르지 않은 카드만 응답으로 바꾼다.
    func regenerate() async {
        // 두 번 누른 다시 제안이 LLM을 두 번 부르지 않게 한다. (위험: 자원소모)
        guard isRegenerateEnabled else { return }
        isBusy = true
        defer { isBusy = false }
        banner = nil
        let kept = cards.filter(\.isSelected)
        let keepIds = kept.map(\.id)
        do {
            let result = try await suggestionAPI.regenerate(sessionId: sessionId, keepIds: keepIds)
            guard result.status == .proposed else {
                // 다른 기기에서 이미 마친 세션.
                onRoute(.summary(sessionId: sessionId))
                return
            }
            replaceUnselected(kept: kept, with: result)
        } catch {
            await handleRegenerateError(APIError.from(error))
        }
    }

    /// 응답에서 남긴 것을 뺀 새 제안으로 고르지 않은 자리를 채운다. 순서는 응답(slot) 순.
    private func replaceUnselected(kept: [Card], with result: ActionSuggestions) {
        let keptById = Dictionary(kept.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for suggestion in result.suggestions where originalContents[suggestion.suggestionId] == nil {
            originalContents[suggestion.suggestionId] = suggestion.content
        }
        var next: [Card] = result.suggestions.map { suggestion in
            keptById[suggestion.suggestionId]
                ?? Card(
                    id: suggestion.suggestionId, content: suggestion.content,
                    sourceTexts: suggestion.sources.compactMap(\.text), isSelected: false)
        }
        // 응답에 남긴 것이 빠져 있으면 앞에 그대로 둔다.
        let returned = Set(result.suggestions.map(\.suggestionId))
        let missing = kept.filter { !returned.contains($0.id) }
        if !missing.isEmpty {
            next = missing + next
        }
        cards = next
        regenerationsLeft = result.regenerationsLeft
        lastFinish = nil
    }

    private func handleRegenerateError(_ error: APIError) async {
        guard case .server(let status, _, _) = error else {
            banner = Self.regenerateFailedBanner
            return
        }
        switch (status, ServerErrorCode(error)) {
        case (404, _):
            onClose(Self.notFoundNotice)
        case (409, .regenerateLimit):
            regenerationsLeft = 0
        case (409, .suggestionInProgress):
            banner = ErrorText.message(for: error, on: .actionRegenerate)
        case (422, .validationFailed):
            isBusy = false
            await loadSuggestions()
        case (503, .actionUnavailable):
            banner = ErrorText.message(for: error, on: .actionRegenerate)
        default:
            banner = Self.regenerateFailedBanner
        }
    }

    static var regenerateFailedBanner: String { String(localized: .actionSuggestRegenerateFailedBanner) }

    // MARK: 고치기

    /// 카드의 "고치기". 처음 값은 지금 문구.
    func startEdit(_ cardId: String) {
        guard !isBusy, let card = cards.first(where: { $0.id == cardId }) else { return }
        editText = card.content
        editingCardId = cardId
    }

    /// 입력. 최대 글자 수를 넘는 것은 자른다.
    func setEditText(_ text: String) {
        guard let max = contentMaxLength, text.count > max else {
            editText = text
            return
        }
        editText = String(text.prefix(max))
    }

    /// "완료". 앞뒤 공백을 지운 글로 카드 문구를 바꾸고 그 카드를 고른다. 문구는 기기에만 둔다.
    func finishEdit() {
        guard !isBusy, isEditDoneEnabled, let cardId = editingCardId,
            let index = cards.firstIndex(where: { $0.id == cardId })
        else { return }
        cards[index].content = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        cards[index].isSelected = true
        editingCardId = nil
    }

    func cancelEdit() {
        editingCardId = nil
    }
}

/// 읽은 시간 표기(S10 머리, S11 숫자 칸).
enum ReadTime {
    /// 60초 미만 "1분 미만", 1시간 미만 "N분"(버림), 그 위 "N시간 M분"(M이 0이면 "N시간").
    static func text(seconds: Int) -> String {
        if seconds < 60 { return String(localized: .actionSuggestReadTimeUnderMinute) }
        let minutes = seconds / 60
        if minutes < 60 { return String(localized: .actionSuggestReadTimeMinutes(minutes)) }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0
            ? String(localized: .actionSuggestReadTimeHours(hours))
            : String(localized: .actionSuggestReadTimeHoursMinutes(hours, rest))
    }
}
