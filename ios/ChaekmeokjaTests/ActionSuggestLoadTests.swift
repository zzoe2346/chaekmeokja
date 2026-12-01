import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ActionSuggestLoadTests {
    @Test("ACT-01 V1 .action(\"se_1\") 화면이 뜸 → POST …/action-suggestions 1번, GET …/summary 1번")
    func appearCallsSuggestionsAndSummaryOnce() async throws {
        let harness = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed()))

        #expect(harness.suggestionAPI.suggestionsCalls == ["se_1"])
        #expect(harness.summaryAPI.calls == ["se_1"])
    }

    @Test("ACT-01 V2 200 proposed 제안 3개 → 카드 3개가 slot 순, 근거 문장 글, 고른 것 0개, 저장 꺼짐 / 제안 1개 → 카드 1개")
    func proposedShowsCardsInSlotOrder() async throws {
        let harness = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(slots: [1, 2, 3])))

        #expect(harness.model.phase == .proposed)
        #expect(harness.model.statusTitle == nil)
        #expect(harness.model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])
        #expect(harness.model.cards.map(\.content) == ["해보기 1", "해보기 2", "해보기 3"])
        #expect(harness.model.cards.map(\.sourceTexts) == [["근거 문장 1"], ["근거 문장 2"], ["근거 문장 3"]])
        #expect(harness.model.cards.filter(\.isSelected).isEmpty)
        #expect(harness.model.isSaveEnabled == false)

        let single = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(slots: [1])))
        #expect(single.model.cards.count == 1)
        #expect(single.model.cards.map(\.id) == ["sg_1"])
    }

    @Test("ACT-01 V3 요약 readSeconds 3480, savedCount 3 → 머리 \"58분 읽고 문장 3개\" / 요약 500 → 머리 비움, 카드는 그대로")
    func headerComesFromSummary() async throws {
        let harness = await ActionSuggestHarness.loaded(
            .success(ActionSuggestFixtures.proposed()),
            summary: .success(ActionSuggestFixtures.summary(readSeconds: 3480, savedCount: 3))
        )
        #expect(harness.model.headerText == "58분 읽고 문장 3개")

        let failed = await ActionSuggestHarness.loaded(
            .success(ActionSuggestFixtures.proposed()),
            summary: .failure(ActionSuggestFixtures.serverError)
        )
        #expect(failed.model.headerText == nil)
        #expect(failed.model.phase == .proposed)
        #expect(failed.model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])
    }

    @Test("ACT-01 V4 409 NO_HIGHLIGHTS·200 finished → [.summary] / 409 INVALID_STATE → [.review]. 대조군: proposed → 없음")
    func routesByFirstResponse() async throws {
        let noHighlights = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.noHighlights))
        #expect(noHighlights.routes.routes == [.summary(sessionId: "se_1")])

        let finished = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.finished))
        #expect(finished.routes.routes == [.summary(sessionId: "se_1")])

        let invalidState = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.invalidState))
        #expect(invalidState.routes.routes == [.review(sessionId: "se_1")])

        // 대조군: proposed
        let proposed = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed()))
        await ActionSuggestWaiting.settle()
        #expect(proposed.routes.routes.isEmpty)
    }

    @Test("ACT-07 V5 닫기 → 세션 화면 닫힘, 서재 문구 없음, finish 0번")
    func closeLeavesWithoutNoticeOrFinish() async throws {
        let harness = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed()))
        #expect(harness.closes.notices.isEmpty)

        harness.model.close()
        await ActionSuggestWaiting.settle()

        #expect(harness.closes.notices == [nil])
        #expect(harness.suggestionAPI.finishCalls.isEmpty)
        #expect(harness.routes.routes.isEmpty)
    }

    @Test("ACT-01 V6 404 → 세션 화면 닫힘, 서재 문구 \"독서를 찾지 못했어요\" / 연결 실패 → \"해보기를 불러오지 못했어요\", 다시 해 보기에 200 → 카드")
    func notFoundClosesAndOfflineRetries() async throws {
        let notFound = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.notFound))
        #expect(notFound.closes.notices == ["독서를 찾지 못했어요"])

        let offline = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.offline))
        #expect(offline.model.phase == .failed)
        #expect(offline.model.statusTitle == "해보기를 불러오지 못했어요")
        #expect(offline.model.cards.isEmpty)
        #expect(offline.closes.notices.isEmpty)

        offline.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed()))
        await offline.model.retry()

        #expect(offline.suggestionAPI.suggestionsCalls == ["se_1", "se_1"])
        #expect(offline.model.phase == .proposed)
        #expect(offline.model.statusTitle == nil)
        #expect(offline.model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])
    }

    @Test("ACT-01 V7 409 SUGGESTION_IN_PROGRESS → \"해볼 것을 고르고 있어요\", 시간이 지나도 POST 합 1번 / 다시 해 보기 → POST 2번째")
    func inProgressDoesNotRetryByItself() async throws {
        let harness = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.inProgress))
        #expect(harness.model.phase == .inProgress)
        #expect(harness.model.statusTitle == "해볼 것을 고르고 있어요")

        await ActionSuggestWaiting.settle(milliseconds: 500)
        #expect(harness.suggestionAPI.suggestionsCalls.count == 1)

        harness.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed()))
        await harness.model.retry()

        #expect(harness.suggestionAPI.suggestionsCalls.count == 2)
        #expect(harness.model.phase == .proposed)
        #expect(harness.model.cards.count == 3)
    }

    @Test("ACT-04 V21 첫 POST 503 → 만들지 못함 안내 / 다시 해 보기 → POST 2번째, 카드 / 넘기기 → [.summary], finish 0번")
    func unavailableRetriesOrSkipsToSummary() async throws {
        let harness = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        #expect(harness.model.phase == .unavailable)
        #expect(harness.model.statusTitle == "지금은 해보기를 만들지 못했어요")

        harness.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed()))
        await harness.model.retry()
        #expect(harness.suggestionAPI.suggestionsCalls.count == 2)
        #expect(harness.model.phase == .proposed)
        #expect(harness.model.cards.map(\.id) == ["sg_1", "sg_2", "sg_3"])

        let skipping = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        #expect(skipping.model.phase == .unavailable)

        await skipping.model.skip()
        await ActionSuggestWaiting.settle()

        #expect(skipping.routes.routes == [.summary(sessionId: "se_1")])
        #expect(skipping.suggestionAPI.finishCalls.isEmpty)
        #expect(skipping.closes.notices.isEmpty)
    }
}
