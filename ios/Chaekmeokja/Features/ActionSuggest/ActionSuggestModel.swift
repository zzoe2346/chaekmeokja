import APIClient
import Foundation
import Observation

/// 해보기 제안(S10, `v2-Action`). 들어오면 제안과 요약을 함께 부른다.
@MainActor
@Observable
final class ActionSuggestModel {
    enum Phase: Equatable {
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

    static let title = "오늘 먹은 문장으로 해볼 만한 것"
    static let notFoundNotice = "독서를 찾지 못했어요"

    private(set) var phase: Phase = .loading
    private(set) var cards: [Card] = []
    /// "58분 읽고 문장 3개". 요약을 받지 못하면 nil.
    private(set) var headerText: String?

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let suggestionAPI: any ActionSuggestionAPI
    @ObservationIgnored private let summaryAPI: any SessionSummaryAPI
    @ObservationIgnored private let onRoute: @MainActor (SessionRoute) -> Void
    @ObservationIgnored private let onClose: @MainActor (_ notice: String?) -> Void
    @ObservationIgnored private let config: @MainActor () -> AppConfig?
    /// 제안 요청이 도는 중. 두 번 누른 "다시 해 보기"가 LLM을 두 번 부르지 않게 한다. (위험: 자원소모)
    @ObservationIgnored private var isRequesting = false
    /// 화면이 다시 나타나도(`.task`가 다시 돌아도) 다시 부르지 않는다. 고른 것을 잃지 않게 한다.
    @ObservationIgnored private var didAppear = false

    init(
        sessionId: String,
        suggestionAPI: any ActionSuggestionAPI,
        summaryAPI: any SessionSummaryAPI,
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        onClose: @escaping @MainActor (_ notice: String?) -> Void,
        config: @escaping @MainActor () -> AppConfig? = { nil }
    ) {
        self.sessionId = sessionId
        self.suggestionAPI = suggestionAPI
        self.summaryAPI = summaryAPI
        self.onRoute = onRoute
        self.onClose = onClose
        self.config = config
    }

    // MARK: 보이는 값

    var statusTitle: String? {
        switch phase {
        case .loading, .inProgress: "해보기를 만들고 있어요"
        case .unavailable: "지금은 해보기를 만들지 못했어요"
        case .failed: "해보기를 불러오지 못했어요"
        case .proposed: nil
        }
    }

    /// 503 안내 아래 줄.
    var statusDetail: String? {
        phase == .unavailable ? "남긴 문장은 모두 저장됐어요. 잠시 뒤에 다시 해 보거나 넘어가도 돼요." : nil
    }

    var selectedCount: Int { cards.filter(\.isSelected).count }

    var isSaveEnabled: Bool { phase == .proposed && selectedCount > 0 }

    // MARK: 불러오기

    /// 화면이 뜰 때. 제안(POST)과 요약을 함께 부르고 둘 다 끝나면 돌아온다.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        async let header: Void = loadHeader()
        await loadSuggestions()
        await header
    }

    /// "다시 해 보기".
    func retry() async {
        await loadSuggestions()
    }

    private func loadHeader() async {
        guard let summary = try? await summaryAPI.summary(sessionId: sessionId) else { return }
        headerText = "\(ReadTime.text(seconds: summary.readSeconds)) 읽고 문장 \(summary.savedCount)개"
    }

    private func loadSuggestions() async {
        guard !isRequesting else { return }
        isRequesting = true
        defer { isRequesting = false }
        phase = .loading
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
        cards = result.suggestions.map { suggestion in
            Card(
                id: suggestion.suggestionId, content: suggestion.content,
                sourceTexts: suggestion.sources.compactMap(\.text), isSelected: false)
        }
        phase = .proposed
    }

    private func handleLoadError(_ error: APIError) {
        guard case .server(let status, let code, _) = error else {
            phase = .failed
            return
        }
        switch (status, code) {
        case (404, _):
            onClose(Self.notFoundNotice)
        case (409, "NO_HIGHLIGHTS"):
            onRoute(.summary(sessionId: sessionId))
        case (409, "INVALID_STATE"):
            onRoute(.review(sessionId: sessionId))
        case (409, "SUGGESTION_IN_PROGRESS"):
            phase = .inProgress
        case (503, "ACTION_UNAVAILABLE"):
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

    /// "넘기기". 첫 제안을 만들지 못했으면 finish 없이 요약으로 간다(상태가 `none`이라 finish는 409).
    func skip() async {
        guard phase == .unavailable else { return }
        onRoute(.summary(sessionId: sessionId))
    }
}

/// 읽은 시간 표기(S10 머리, S11 숫자 칸).
enum ReadTime {
    /// 60초 미만 "1분 미만", 1시간 미만 "N분"(버림), 그 위 "N시간 M분"(M이 0이면 "N시간").
    static func text(seconds: Int) -> String {
        if seconds < 60 { return "1분 미만" }
        let minutes = seconds / 60
        if minutes < 60 { return "\(minutes)분" }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0 ? "\(hours)시간" : "\(hours)시간 \(rest)분"
    }
}
