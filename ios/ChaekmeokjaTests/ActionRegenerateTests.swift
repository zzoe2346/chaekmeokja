import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ActionRegenerateTests {
    @Test("ACT-02 V16 slot 1 고쳐 고름 \"A\", 다시 제안받기 → keepIds [slot 1] → slot 1은 \"A\" 고름, slot 2·3 새 문구 안 고름")
    func regenerateKeepsSelectedCard() async throws {
        let harness = await ActionFinishSetup.loaded()
        let model = harness.model
        harness.suggestionAPI.scriptRegenerate(
            .success(
                ActionSuggestions(
                    status: .proposed,
                    suggestions: [
                        ActionSuggestFixtures.suggestion(slot: 1),
                        ActionRegenerateSetup.newSuggestion(slot: 2),
                        ActionRegenerateSetup.newSuggestion(slot: 3),
                    ],
                    regenerationsLeft: 1
                )))

        model.startEdit("sg_1")
        model.setEditText("A")
        model.finishEdit()
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1"])

        await model.regenerate()
        await ActionSuggestWaiting.until { !model.isBusy }

        #expect(harness.suggestionAPI.regenerateCalls == [ActionRegenerateCall(sessionId: "se_1", keepIds: ["sg_1"])])
        #expect(model.cards.map(\.id) == ["sg_1", "sg_new_2", "sg_new_3"])
        #expect(model.cards.map(\.content) == ["A", "새 해보기 2", "새 해보기 3"])
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1"])
    }

    @Test("ACT-02 V17 남은 2 → \"2번 남았어요\" / 0 → 꺼짐, max 3이면 \"3번까지예요\" / max 없음 → \"다 썼어요\"")
    func regenerationTextShowsLeftOrLimit() async throws {
        let two = await ActionFinishSetup.loaded(
            suggestions: ActionSuggestFixtures.proposed(regenerationsLeft: 2),
            config: ActionRegenerateSetup.config(maxRegenerations: 3)
        )
        #expect(two.model.regenerationText == "다시 제안받기 2번 남았어요. 고르지 않은 것만 바뀌어요")
        #expect(two.model.isRegenerateEnabled == true)

        let usedUp = await ActionFinishSetup.loaded(
            suggestions: ActionSuggestFixtures.proposed(regenerationsLeft: 0),
            config: ActionRegenerateSetup.config(maxRegenerations: 3)
        )
        #expect(usedUp.model.isRegenerateEnabled == false)
        #expect(usedUp.model.regenerationText == "다시 제안은 한 번 독서에 3번까지예요")

        let noMax = await ActionFinishSetup.loaded(
            suggestions: ActionSuggestFixtures.proposed(regenerationsLeft: 0),
            config: ActionRegenerateSetup.config(maxRegenerations: nil)
        )
        #expect(noMax.model.isRegenerateEnabled == false)
        #expect(noMax.model.regenerationText == "다시 제안을 다 썼어요")
    }

    @Test("ACT-02 V18 카드 3개 모두 고름 → 꺼짐. 대조군: 2개 고름 → 켜짐 / regenerate 409 REGENERATE_LIMIT → 꺼짐")
    func regenerateDisabledWhenAllSelectedOrLimit() async throws {
        let harness = await ActionFinishSetup.loaded()
        let model = harness.model
        harness.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.regenerateLimit))

        model.toggle("sg_1")
        model.toggle("sg_2")
        model.toggle("sg_3")
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1", "sg_2", "sg_3"])
        #expect(model.isRegenerateEnabled == false)

        // 대조군: 2개 고름
        model.toggle("sg_3")
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1", "sg_2"])
        #expect(model.isRegenerateEnabled == true)

        await model.regenerate()
        await ActionSuggestWaiting.until { !model.isBusy }

        #expect(harness.suggestionAPI.regenerateCalls.count == 1)
        #expect(model.isBusy == false)
        #expect(model.isRegenerateEnabled == false)
    }

    @Test("ACT-02 V18b regenerate 연결 실패 → 띠, 카드와 고름 그대로 / 422 VALIDATION_FAILED → POST 1번 더, 고른 것 0개")
    func regenerateFailuresKeepOrReload() async throws {
        let offline = await ActionFinishSetup.loaded()
        offline.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.offline))
        offline.model.toggle("sg_2")
        await offline.model.regenerate()
        await ActionSuggestWaiting.until { offline.model.banner != nil && !offline.model.isBusy }

        #expect(offline.model.banner == "다시 제안하지 못했어요. 다시 해 주세요")
        #expect(offline.model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])
        #expect(offline.model.cards.map(\.content) == ["해보기 1", "해보기 2", "해보기 3"])
        #expect(ActionFinishSetup.selectedIds(offline.model) == ["sg_2"])

        let validation = await ActionFinishSetup.loaded()
        validation.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.validation))
        validation.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed(prefix: "새 해보기")))
        validation.model.toggle("sg_1")
        await validation.model.regenerate()
        await ActionSuggestWaiting.until { validation.suggestionAPI.suggestionsCalls.count >= 2 }
        await ActionSuggestWaiting.settle()

        #expect(validation.suggestionAPI.regenerateCalls.count == 1)
        #expect(validation.suggestionAPI.suggestionsCalls == ["se_1", "se_1"])
        #expect(ActionFinishSetup.selectedIds(validation.model) == [])
        #expect(validation.model.cards.count == 3)
    }

    @Test("ACT-04 V19 regenerate 503 → 카드 그대로, 띠, 남은 횟수 그대로 / 응답 전 다시 제안받기 두 번 → regenerate 1번")
    func regenerateUnavailableAndDoubleTap() async throws {
        let unavailable = await ActionFinishSetup.loaded()
        unavailable.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.unavailable))
        await unavailable.model.regenerate()
        await ActionSuggestWaiting.until { unavailable.model.banner != nil && !unavailable.model.isBusy }

        #expect(unavailable.model.cards.map(\.content) == ["해보기 1", "해보기 2", "해보기 3"])
        #expect(unavailable.model.banner == "다시 제안하지 못했어요. 잠시 뒤에 다시 해 주세요")
        #expect(unavailable.model.regenerationText == "다시 제안받기 2번 남았어요. 고르지 않은 것만 바뀌어요")
        #expect(unavailable.model.isRegenerateEnabled == true)

        let gate = ActionGate()
        let twice = await ActionFinishSetup.loaded()
        twice.suggestionAPI.scriptRegenerate(
            .success(ActionSuggestFixtures.proposed(prefix: "새 해보기", regenerationsLeft: 1), gate: gate))
        let model = twice.model

        let first = Task { await model.regenerate() }
        await ActionSuggestWaiting.until { twice.suggestionAPI.regenerateCalls.count >= 1 }
        #expect(model.isBusy == true)
        let second = Task { await model.regenerate() }
        await ActionSuggestWaiting.settle()

        gate.open()
        await first.value
        await second.value
        await ActionSuggestWaiting.settle()

        #expect(twice.suggestionAPI.regenerateCalls.count == 1)
    }

    @Test("ACT-07 V20b 닫고 다시 엶, 같은 제안·남은 1 → 같은 문구, \"1번 남았어요\", 고른 것 0. 대조군: 바뀐 문구·남은 0 → 꺼짐")
    func reopenShowsServerState() async throws {
        let first = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(regenerationsLeft: 1)))
        first.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed(regenerationsLeft: 1)))
        first.model.toggle("sg_1")

        let reopened = await ActionRegenerateSetup.reopen(first)

        #expect(first.suggestionAPI.suggestionsCalls == ["se_1", "se_1"])
        #expect(reopened.model.cards.map(\.content) == ["해보기 1", "해보기 2", "해보기 3"])
        #expect(reopened.model.regenerationText == "다시 제안받기 1번 남았어요. 고르지 않은 것만 바뀌어요")
        #expect(ActionFinishSetup.selectedIds(reopened.model) == [])
        #expect(reopened.model.isRegenerateEnabled == true)

        // 대조군: 다시 연 POST가 바뀐 문구와 남은 0
        let other = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(regenerationsLeft: 1)))
        other.suggestionAPI.scriptSuggestions(
            .success(ActionSuggestFixtures.proposed(prefix: "바뀐 해보기", regenerationsLeft: 0)))

        let changed = await ActionRegenerateSetup.reopen(other)

        #expect(changed.model.cards.map(\.content) == ["바뀐 해보기 1", "바뀐 해보기 2", "바뀐 해보기 3"])
        #expect(changed.model.isRegenerateEnabled == false)
    }
}
