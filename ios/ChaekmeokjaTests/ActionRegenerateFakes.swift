import APIClient
import Foundation

@testable import Chaekmeokja

/// 해보기 제안(S10)의 다시 제안받기 테스트가 쓰는 도우미.
enum ActionRegenerateSetup {
    /// `maxRegenerations`를 가진 설정. 나머지는 `ActionSuggestFixtures.config()`와 같다.
    static func config(maxRegenerations: Int?) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            actionContentMaxLength: 200,
            maxRegenerations: maxRegenerations
        )
    }

    /// 다시 제안으로 새로 생긴 제안. id는 `sg_new_<slot>`, 문구는 `새 해보기 <slot>`.
    static func newSuggestion(slot: Int) -> ActionSuggestion {
        ActionSuggestion(
            suggestionId: "sg_new_\(slot)",
            content: "새 해보기 \(slot)",
            sources: [
                ActionSuggestionSource(
                    highlightId: "hl_\(slot)",
                    text: ActionSuggestFixtures.sourceText(slot: slot),
                    bookTitle: "[책 제목]",
                    page: 10 + slot
                )
            ]
        )
    }

    /// 같은 가짜 API로 S10을 새로 만들어 연다(닫고 다시 엶).
    @MainActor
    static func reopen(_ harness: ActionSuggestHarness) async -> ActionSuggestHarness {
        let reopened = ActionSuggestHarness(
            suggestionAPI: harness.suggestionAPI,
            summaryAPI: harness.summaryAPI
        )
        await reopened.model.onAppear()
        return reopened
    }
}
