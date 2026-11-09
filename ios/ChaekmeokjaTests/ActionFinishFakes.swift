import APIClient
import Foundation

@testable import Chaekmeokja

/// 해보기 제안(S10)의 고르기·저장·고치기 테스트가 쓰는 도우미.
enum ActionFinishSetup {
    static let saveFailedBanner = "저장하지 못했어요. 다시 해 주세요"
    static let inProgressBanner = "해보기를 만들고 있어요. 잠시 뒤에 다시 해 주세요"

    /// 제안 slot 1·2·3을 띄운 화면. finish 응답은 `finish` 순서대로 준다.
    @MainActor
    static func loaded(
        finish: [ActionReply<[SessionSummaryAction]>] = [],
        suggestions: ActionSuggestions = ActionSuggestFixtures.proposed(),
        config: AppConfig? = ActionSuggestFixtures.config()
    ) async -> ActionSuggestHarness {
        let harness = ActionSuggestHarness(
            suggestionAPI: FakeActionSuggestionAPI(suggestions: [.success(suggestions)], finish: finish),
            config: config
        )
        await harness.model.onAppear()
        return harness
    }

    /// 고른 카드의 id, 카드 순.
    @MainActor
    static func selectedIds(_ model: ActionSuggestModel) -> [String] {
        model.cards.filter(\.isSelected).map(\.id)
    }

    /// 근거 문장 글 하나를 가진 제안 하나(`sg_1`)의 `proposed` 응답.
    static func proposed(sourceText: String) -> ActionSuggestions {
        ActionSuggestions(
            status: .proposed,
            suggestions: [
                ActionSuggestion(
                    suggestionId: "sg_1",
                    content: "해보기 1",
                    sources: [
                        ActionSuggestionSource(highlightId: "hl_1", text: sourceText, bookTitle: "[책 제목]", page: 11)
                    ]
                )
            ],
            regenerationsLeft: 2
        )
    }
}

/// 화면 모델이 끝날 때까지 기다리는 도우미. MainActor 화면 모델을 만지므로 MainActor에 둔다.
@MainActor
enum ActionFinishWaiting {
    /// finish가 `count`번 불릴 때까지 기다린다.
    static func finishCalls(_ harness: ActionSuggestHarness, count: Int) async {
        await ActionSuggestWaiting.until { harness.suggestionAPI.finishCalls.count >= count }
    }
}
