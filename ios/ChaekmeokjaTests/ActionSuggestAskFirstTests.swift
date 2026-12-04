import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 제안을 받을지 먼저 묻기. 되짚어 보기 마치기 뒤에만 묻고, 받기 전에는 제안(LLM)을 부르지 않는다.
@MainActor
@Suite
struct ActionSuggestAskFirstTests {
    @Test(
        "AI-ASK V1 먼저 묻기로 들어옴 → 묻는 제목, AI 꼬리표, 제안 POST 0번, 부제는 받음 / \"제안 받기\" → 제안 POST 1번, 카드 3개. 대조군: 묻지 않기 → 들어오자마자 POST 1번"
    )
    func asksBeforeCallingSuggestions() async {
        let harness = ActionSuggestHarness(
            suggestionAPI: FakeActionSuggestionAPI(suggestions: [.success(ActionSuggestFixtures.proposed())]),
            asksFirst: true)
        await harness.model.onAppear()

        #expect(harness.model.phase == .asking)
        #expect(harness.model.screenTitle == "이번 문장으로 해볼 것을 AI가 골라 드릴까요?")
        #expect(harness.model.showsAIBadge)
        #expect(harness.model.headerText == "58분 읽고 문장 3개")
        #expect(harness.suggestionAPI.suggestionsCalls.isEmpty)

        await harness.model.acceptSuggestions()

        #expect(harness.model.phase == .proposed)
        #expect(harness.model.screenTitle == "이번 독서 문장으로 해볼 것")
        #expect(harness.suggestionAPI.suggestionsCalls == [ActionSuggestFixtures.sessionId])
        #expect(harness.model.cards.count == 3)

        // 대조군: 서재 "이어서 하기"처럼 묻지 않으면 들어오자마자 부른다.
        let direct = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed()))
        #expect(direct.model.phase == .proposed)
        #expect(direct.suggestionAPI.suggestionsCalls == [ActionSuggestFixtures.sessionId])
    }

    @Test(
        "AI-ASK V2 묻는 화면에서 \"건너뛰기\" → 독서 끝(.summary)으로, 제안 POST 0번, finish 0번. 대조군: 제안을 받은 뒤 건너뛰기 → finish {accept: []} 1번"
    )
    func skipBeforeSuggestionsGoesToSummary() async {
        let harness = ActionSuggestHarness(
            suggestionAPI: FakeActionSuggestionAPI(suggestions: [.success(ActionSuggestFixtures.proposed())]),
            asksFirst: true)
        await harness.model.onAppear()

        await harness.model.skip()

        #expect(harness.routes.routes == [.summary(sessionId: ActionSuggestFixtures.sessionId)])
        #expect(harness.suggestionAPI.suggestionsCalls.isEmpty)
        #expect(harness.suggestionAPI.finishCalls.isEmpty)

        // 대조군: 받은 뒤에는 finish로 넘긴다.
        let proposed = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed()))
        proposed.suggestionAPI.scriptFinish(.success([]))
        await proposed.model.skip()
        #expect(proposed.suggestionAPI.finishCalls.count == 1)
        #expect(proposed.suggestionAPI.finishCalls.first?.accept == [])
    }
}
