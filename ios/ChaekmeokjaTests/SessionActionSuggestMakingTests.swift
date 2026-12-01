import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 제안(S10)을 만드는 중 화면과 바쁨·한도 문구(SEO-232 V3).
@MainActor
@Suite
struct SessionActionSuggestMakingTests {
    @Test(
        "SEO-232 V3 제안 응답을 막아 둔 동안(.loading) → statusTitle \"해볼 것을 고르고 있어요\", 자리 카드 3개, 카드 0개 / 제안 3개가 옴 → statusTitle nil, 자리 카드 0개",
        .timeLimit(.minutes(1))
    )
    func loadingShowsPlaceholderCards() async {
        let gate = UploadGate()
        let routes = ActionRouteRecorder()
        let closes = ActionCloseRecorder()
        let config = ActionSuggestFixtures.config()
        let model = ActionSuggestModel(
            sessionId: ActionSuggestFixtures.sessionId,
            suggestionAPI: HeldSuggestionAPI(gate: gate, suggestions: ActionSuggestFixtures.proposed()),
            summaryAPI: FakeSessionSummaryAPI(.success(ActionSuggestFixtures.summary())),
            onRoute: { route in routes.record(route) },
            onClose: { notice in closes.record(notice) },
            config: { config }
        )

        let appear = Task { await model.onAppear() }
        await gate.arrival()

        #expect(model.phase == .loading)
        #expect(model.statusTitle == "해볼 것을 고르고 있어요")
        #expect(model.placeholderCardCount == 3)
        #expect(model.cards.isEmpty)

        gate.open()
        await appear.value

        #expect(model.phase == .proposed)
        #expect(model.statusTitle == nil)
        #expect(model.placeholderCardCount == 0)
        #expect(model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])
        #expect(routes.routes.isEmpty)
        #expect(closes.notices.isEmpty)
    }

    @Test(
        "SEO-232 V3 첫 제안 409 SUGGESTION_IN_PROGRESS → statusTitle \"해볼 것을 고르고 있어요\", 자리 카드 3개. 대조군: 503 ACTION_UNAVAILABLE·연결 실패 → 자리 카드 0개"
    )
    func inProgressShowsPlaceholderCards() async {
        let inProgress = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.inProgress))

        #expect(inProgress.model.phase == .inProgress)
        #expect(inProgress.model.statusTitle == "해볼 것을 고르고 있어요")
        #expect(inProgress.model.placeholderCardCount == 3)

        // 대조군
        let unavailable = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        #expect(unavailable.model.phase == .unavailable)
        #expect(unavailable.model.placeholderCardCount == 0)

        let offline = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.offline))
        #expect(offline.model.phase == .failed)
        #expect(offline.model.placeholderCardCount == 0)
    }

    @Test(
        "SEO-232 V3 저장·다시 제안이 409 SUGGESTION_IN_PROGRESS → 띠 \"해볼 것을 고르고 있어요. 잠시만 기다려 주세요\" / 다시 제안 다 씀, maxRegenerations 2 → \"다시 제안은 한 번 독서에 2번까지예요\". 대조군: 저장 500 → 저장 실패 띠"
    )
    func busyAndLimitCopy() async {
        let saving = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.inProgress)])
        saving.model.toggle("sg_1")
        await saving.model.save()

        #expect(saving.model.banner == "해볼 것을 고르고 있어요. 잠시만 기다려 주세요")
        #expect(ActionFinishSetup.selectedIds(saving.model) == ["sg_1"])

        let regenerating = await ActionFinishSetup.loaded()
        regenerating.suggestionAPI.scriptRegenerate(.failure(ActionSuggestFixtures.inProgress))
        await regenerating.model.regenerate()

        #expect(regenerating.suggestionAPI.regenerateCalls.count == 1)
        #expect(regenerating.model.banner == "해볼 것을 고르고 있어요. 잠시만 기다려 주세요")

        let usedUp = await ActionFinishSetup.loaded(
            suggestions: ActionSuggestFixtures.proposed(regenerationsLeft: 0),
            config: ActionRegenerateSetup.config(maxRegenerations: 2)
        )
        #expect(usedUp.model.isRegenerateEnabled == false)
        #expect(usedUp.model.regenerationText == "다시 제안은 한 번 독서에 2번까지예요")

        // 대조군: 바쁨이 아닌 저장 실패는 다른 띠.
        let failing = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.serverError)])
        failing.model.toggle("sg_1")
        await failing.model.save()

        #expect(failing.model.banner == "저장하지 못했어요. 다시 해 주세요")
    }
}

/// 첫 제안(`POST …/action-suggestions`)을 문이 열릴 때까지 붙잡는 가짜. 문에 닿은 것은 `UploadGate.arrival()`로 안다.
private final class HeldSuggestionAPI: ActionSuggestionAPI, Sendable {
    private let gate: UploadGate
    private let proposed: ActionSuggestions

    init(gate: UploadGate, suggestions: ActionSuggestions) {
        self.gate = gate
        self.proposed = suggestions
    }

    func suggestions(sessionId: String) async throws -> ActionSuggestions {
        await gate.wait()
        return proposed
    }

    func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions {
        throw ActionSuggestFixtures.serverError
    }

    func finish(sessionId: String, accept: [ActionAccept], idempotencyKey: String) async throws
        -> [SessionSummaryAction]
    {
        throw ActionSuggestFixtures.serverError
    }
}
