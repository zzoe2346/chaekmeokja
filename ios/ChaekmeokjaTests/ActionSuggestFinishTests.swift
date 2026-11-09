import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ActionSuggestFinishTests {
    @Test("ACT-02 V8 slot 1·3 고름 → \"2개 저장\" / slot 1 다시 누름 → \"1개 저장\" / 모두 풂 → \"저장\" 꺼짐")
    func saveTitleCountsSelection() async throws {
        let harness = await ActionFinishSetup.loaded()
        let model = harness.model

        model.toggle("sg_1")
        model.toggle("sg_3")
        #expect(model.saveTitle == "2개 저장")
        #expect(model.isSaveEnabled == true)

        model.toggle("sg_1")
        #expect(model.saveTitle == "1개 저장")
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_3"])

        model.toggle("sg_3")
        #expect(model.saveTitle == "저장")
        #expect(model.isSaveEnabled == false)
        #expect(ActionFinishSetup.selectedIds(model) == [])
    }

    @Test("ACT-02 V9 slot 3, 1 순으로 고르고 저장 → accept slot 순, content 없음, 키 있음 → 201 → [.summary]")
    func saveSendsSelectionInSlotOrder() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [.success([ActionSuggestFixtures.savedAction(1)])])
        let model = harness.model

        model.toggle("sg_3")
        model.toggle("sg_1")
        await model.save()
        await ActionSuggestWaiting.until { !harness.routes.routes.isEmpty }

        let calls = harness.suggestionAPI.finishCalls
        #expect(calls.count == 1)
        let call = try #require(calls.first)
        #expect(call.sessionId == "se_1")
        #expect(call.accept == [ActionAccept(suggestionId: "sg_1"), ActionAccept(suggestionId: "sg_3")])
        #expect(call.accept.allSatisfy { $0.content == nil })
        #expect(call.idempotencyKey.isEmpty == false)
        #expect(harness.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test("ACT-02 V10 넘기기 → finish 본문 accept: [] → 201 → [.summary]")
    func skipSendsEmptyAccept() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [.success([])])

        await harness.model.skip()
        await ActionSuggestWaiting.until { !harness.routes.routes.isEmpty }

        let calls = harness.suggestionAPI.finishCalls
        #expect(calls.count == 1)
        #expect(calls.first?.sessionId == "se_1")
        #expect(calls.first?.accept == [])
        #expect(harness.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test("ACT-03 V11 slot 2 고치기 \"  매일 10분 걷기  \" 완료 → 고친 문구로 고름, 저장 content / 그대로 완료 → content 없음")
    func editedContentIsSentOnlyWhenChanged() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [.success([])])
        let model = harness.model

        model.startEdit("sg_2")
        #expect(model.editingCardId == "sg_2")
        #expect(model.editText == "해보기 2")
        model.setEditText("  매일 10분 걷기  ")
        model.finishEdit()

        #expect(model.editingCardId == nil)
        #expect(model.cards.map(\.content) == ["해보기 1", "매일 10분 걷기", "해보기 3"])
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_2"])

        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 1)
        #expect(
            harness.suggestionAPI.finishCalls.first?.accept == [
                ActionAccept(suggestionId: "sg_2", content: "매일 10분 걷기")
            ])

        // 처음 문구 그대로 완료 → content 키 없음
        let unchanged = await ActionFinishSetup.loaded(finish: [.success([])])
        unchanged.model.startEdit("sg_2")
        #expect(unchanged.model.editText == "해보기 2")
        unchanged.model.finishEdit()
        #expect(ActionFinishSetup.selectedIds(unchanged.model) == ["sg_2"])

        await unchanged.model.save()
        await ActionFinishWaiting.finishCalls(unchanged, count: 1)
        #expect(unchanged.suggestionAPI.finishCalls.first?.accept == [ActionAccept(suggestionId: "sg_2")])
        #expect(unchanged.suggestionAPI.finishCalls.first?.accept.first?.content == nil)
    }

    @Test("ACT-03 V12 actionContentMaxLength 5 → 6자째 안 들어감, 카운터 \"5 / 5\"(이모지 섞여도) / 공백만 → 완료 꺼짐")
    func editTextIsLimitedByConfig() async throws {
        let harness = await ActionFinishSetup.loaded(
            config: ActionSuggestFixtures.config(actionContentMaxLength: 5))
        let model = harness.model

        model.startEdit("sg_1")
        model.setEditText("가나다라마바")
        #expect(model.editText == "가나다라마")
        #expect(model.editCounterText == "5 / 5")
        #expect(model.isEditDoneEnabled == true)

        model.setEditText("가😀나👍🏽다")
        #expect(model.editText == "가😀나👍🏽다")
        #expect(model.editCounterText == "5 / 5")

        model.setEditText("가😀나👍🏽다라")
        #expect(model.editText == "가😀나👍🏽다")
        #expect(model.editCounterText == "5 / 5")

        model.setEditText("   ")
        #expect(model.isEditDoneEnabled == false)

        // 대조군: 글자가 있으면 켜짐
        model.setEditText(" 가 ")
        #expect(model.isEditDoneEnabled == true)
    }

    @Test("ACT-02 V13 finish 연결 실패 → 띠, 고름 그대로 / 다시 저장 → 같은 키. 대조군: 고름 바꾸고 저장 → 다른 키")
    func offlineFinishKeepsSelectionAndKey() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [
            .failure(ActionSuggestFixtures.offline),
            .failure(ActionSuggestFixtures.offline),
            .success([]),
        ])
        let model = harness.model

        model.toggle("sg_1")
        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 1)
        await ActionSuggestWaiting.until { model.banner != nil }

        #expect(model.banner == "저장하지 못했어요. 다시 해 주세요")
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1"])
        #expect(harness.routes.routes.isEmpty)

        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 2)
        await ActionSuggestWaiting.until { !model.isBusy }

        // 대조군: 고름을 바꾸고 저장
        model.toggle("sg_2")
        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 3)

        let calls = harness.suggestionAPI.finishCalls
        #expect(calls.count == 3)
        #expect(calls[0].accept == [ActionAccept(suggestionId: "sg_1")])
        #expect(calls[1].accept == [ActionAccept(suggestionId: "sg_1")])
        #expect(calls[1].idempotencyKey == calls[0].idempotencyKey)
        #expect(calls[2].accept == [ActionAccept(suggestionId: "sg_1"), ActionAccept(suggestionId: "sg_2")])
        #expect(calls[2].idempotencyKey != calls[0].idempotencyKey)
    }

    @Test("ACT-03 V13b finish 실패 뒤 slot 2 문구만 \"A\" → \"B\"로 고쳐 저장 → 새 키. 대조군: 그대로 다시 저장 → 같은 키")
    func editedContentChangesKey() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [
            .failure(ActionSuggestFixtures.offline),
            .failure(ActionSuggestFixtures.offline),
            .success([]),
        ])
        let model = harness.model

        model.startEdit("sg_2")
        model.setEditText("A")
        model.finishEdit()
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_2"])
        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 1)
        await ActionSuggestWaiting.until { model.banner != nil && !model.isBusy }

        // 대조군: 문구 그대로 다시 저장
        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 2)
        await ActionSuggestWaiting.until { !model.isBusy }

        model.startEdit("sg_2")
        #expect(model.editText == "A")
        model.setEditText("B")
        model.finishEdit()
        #expect(ActionFinishSetup.selectedIds(model) == ["sg_2"])
        await model.save()
        await ActionFinishWaiting.finishCalls(harness, count: 3)

        let calls = harness.suggestionAPI.finishCalls
        #expect(calls.count == 3)
        #expect(calls[0].accept == [ActionAccept(suggestionId: "sg_2", content: "A")])
        #expect(calls[1].accept == [ActionAccept(suggestionId: "sg_2", content: "A")])
        #expect(calls[1].idempotencyKey == calls[0].idempotencyKey)
        #expect(calls[2].accept == [ActionAccept(suggestionId: "sg_2", content: "B")])
        #expect(calls[2].idempotencyKey != calls[0].idempotencyKey)
    }

    @Test("ACT-02 V14 응답 전 저장을 두 번 / 저장 뒤 넘기기 → finish 합 1번")
    func busySaveSendsFinishOnce() async throws {
        let gate = ActionGate()
        let harness = await ActionFinishSetup.loaded(finish: [.success([], gate: gate)])
        let model = harness.model

        model.toggle("sg_1")
        let first = Task { await model.save() }
        await ActionFinishWaiting.finishCalls(harness, count: 1)
        #expect(model.isBusy == true)
        await model.save()
        gate.open()
        await first.value
        await ActionSuggestWaiting.settle()

        #expect(harness.suggestionAPI.finishCalls.count == 1)
        #expect(harness.routes.routes == [.summary(sessionId: "se_1")])

        // 저장 뒤 넘기기
        let skipGate = ActionGate()
        let skipping = await ActionFinishSetup.loaded(finish: [.success([], gate: skipGate)])
        skipping.model.toggle("sg_1")
        let saving = Task { await skipping.model.save() }
        await ActionFinishWaiting.finishCalls(skipping, count: 1)
        await skipping.model.skip()
        skipGate.open()
        await saving.value
        await ActionSuggestWaiting.settle()

        #expect(skipping.suggestionAPI.finishCalls.count == 1)
        #expect(skipping.suggestionAPI.finishCalls.first?.accept == [ActionAccept(suggestionId: "sg_1")])
        #expect(skipping.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test("ACT-02 V14b finish 응답 전 카드 누름, 고치기 완료 → 고름·문구 그대로, finish 본문은 저장을 누른 때의 것")
    func busyIgnoresToggleAndEdit() async throws {
        let gate = ActionGate()
        let harness = await ActionFinishSetup.loaded(finish: [.success([], gate: gate)])
        let model = harness.model

        model.toggle("sg_1")
        let saving = Task { await model.save() }
        await ActionFinishWaiting.finishCalls(harness, count: 1)
        #expect(model.isBusy == true)

        model.toggle("sg_2")
        model.toggle("sg_1")
        model.startEdit("sg_3")
        model.setEditText("바뀐 문구")
        model.finishEdit()

        #expect(ActionFinishSetup.selectedIds(model) == ["sg_1"])
        #expect(model.cards.map(\.content) == ["해보기 1", "해보기 2", "해보기 3"])
        #expect(model.editingCardId == nil)

        gate.open()
        await saving.value
        await ActionSuggestWaiting.settle()

        let calls = harness.suggestionAPI.finishCalls
        #expect(calls.count == 1)
        #expect(calls.first?.accept == [ActionAccept(suggestionId: "sg_1")])
        #expect(harness.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test("ACT-02 V15 finish 422 VALIDATION_FAILED → POST 다시 1번, 고른 것 0개")
    func validationFailedReloadsSuggestions() async throws {
        let harness = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.validation)])
        let model = harness.model
        harness.suggestionAPI.scriptSuggestions(.success(ActionSuggestFixtures.proposed(prefix: "새 해보기")))

        model.toggle("sg_1")
        model.toggle("sg_2")
        await model.save()
        await ActionSuggestWaiting.until { harness.suggestionAPI.suggestionsCalls.count >= 2 }
        await ActionSuggestWaiting.settle()

        #expect(harness.suggestionAPI.finishCalls.count == 1)
        #expect(harness.suggestionAPI.suggestionsCalls == ["se_1", "se_1"])
        #expect(ActionFinishSetup.selectedIds(model) == [])
        #expect(model.cards.count == 3)
        #expect(harness.routes.routes.isEmpty)
    }

    @Test("ACT-02 V15b finish 404 → 닫힘, \"독서를 찾지 못했어요\" / 409 진행 중 → 띠, 고름 그대로 / 500 → 저장 실패 띠")
    func finishErrorsShowBannerOrClose() async throws {
        let notFound = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.notFound)])
        notFound.model.toggle("sg_1")
        await notFound.model.save()
        await ActionSuggestWaiting.until { !notFound.closes.notices.isEmpty }
        #expect(notFound.closes.notices == ["독서를 찾지 못했어요"])
        #expect(notFound.routes.routes.isEmpty)

        let inProgress = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.inProgress)])
        inProgress.model.toggle("sg_1")
        await inProgress.model.save()
        await ActionSuggestWaiting.until { inProgress.model.banner != nil }
        #expect(inProgress.model.banner == "해보기를 만들고 있어요. 잠시 뒤에 다시 해 주세요")
        #expect(ActionFinishSetup.selectedIds(inProgress.model) == ["sg_1"])
        #expect(inProgress.closes.notices.isEmpty)
        #expect(inProgress.routes.routes.isEmpty)

        let serverError = await ActionFinishSetup.loaded(finish: [.failure(ActionSuggestFixtures.serverError)])
        serverError.model.toggle("sg_1")
        await serverError.model.save()
        await ActionSuggestWaiting.until { serverError.model.banner != nil }
        #expect(serverError.model.banner == "저장하지 못했어요. 다시 해 주세요")
        #expect(ActionFinishSetup.selectedIds(serverError.model) == ["sg_1"])
        #expect(serverError.closes.notices.isEmpty)
        #expect(serverError.routes.routes.isEmpty)
    }
}
