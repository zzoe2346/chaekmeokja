import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기를 마친 뒤 문장마다 한 장씩 울림을 남기는 장(SEO-275): 장 수, 기둥 놓기와 저장, 칩, 다음·건너뛰기.
@MainActor
@Suite
struct FeelingStepTests {
    private typealias Fixtures = FeelingStepFixtures
    private typealias Item = FeelingStepModel.Item

    @Test(
        "SEO-275 V5 울림 장 hl_2·hl_3·hl_1(마친 순서) → 상세 GET 3번, 장 3개가 그 순서와 본문, 첫 장 hl_2 \"1 / 3\", PUT 0번. 대조군: 상세 404인 hl_9는 빠져 장 2개 \"1 / 2\""
    )
    func showsOneStepPerSentence() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3", "hl_1"])
        let model = harness.model

        #expect(model.phase == .loaded)
        #expect(harness.server.detailIDs.sorted() == ["hl_1", "hl_2", "hl_3"])
        #expect(
            model.items == [
                Item(id: "hl_2", text: "작은 습관이 큰 차이를 만든다"),
                Item(id: "hl_3", text: "새는 알에서 나오려고 투쟁한다"),
                Item(id: "hl_1", text: "지난 독서에서 남긴 문장"),
            ])
        #expect(model.index == 0)
        #expect(model.currentItem?.id == "hl_2")
        #expect(model.editor?.highlightId == "hl_2")
        #expect(model.progressText == "1 / 3")
        #expect(harness.server.callCount(.feeling) == 0)
        #expect(harness.routes.routes.isEmpty)

        // 대조군: 상세를 못 받은 문장은 뺀다.
        let missing = await FeelingStepHarness.appeared(highlightIds: ["hl_9", "hl_2", "hl_3"])

        #expect(missing.model.items.map(\.id) == ["hl_2", "hl_3"])
        #expect(missing.model.currentItem?.id == "hl_2")
        #expect(missing.model.progressText == "1 / 2")
        #expect(missing.routes.routes.isEmpty)
    }

    @Test(
        "SEO-275 V6 울림 장 문장을 하나도 받지 못함(모두 404) → 장 없이 해보기 제안 .action(se_1) 1번, PUT 0번. 대조군: next summary면 .summary(se_1)"
    )
    func noLoadedSentenceGoesStraightToNext() async throws {
        let none = await FeelingStepHarness.appeared(highlightIds: ["hl_8", "hl_9"])

        #expect(none.model.items.isEmpty)
        #expect(none.routes.routes == [.action(sessionId: "se_1")])
        #expect(none.server.callCount(.feeling) == 0)

        let summary = await FeelingStepHarness.appeared(highlightIds: ["hl_9"], next: .summary)

        #expect(summary.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test(
        "SEO-275 V7 감상 없는 hl_2에서 기둥을 4에 놓음 → PUT hl_2 1번(rating 4, emotions [], memo \"\"), 기둥 4·단계 새겨짐. 다시 2에 놓으면 PUT rating 2. 대조군: 1(스쳐 감)에 놓아도 PUT rating 1"
    )
    func releaseSavesRating() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        await model.release(Fixtures.release(4))

        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: "")])
        #expect(harness.server.serverFeeling(id: "hl_2")?.rating == 4)
        #expect(model.pillarSelection == 4)
        #expect(model.editor?.value.rating == 4)
        #expect(model.levelName == "새겨짐")
        #expect(model.levelMeaning == "오래 기억하고 싶음")

        await model.release(Fixtures.release(2, before: 4))

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: ""),
                FeelingCall(id: "hl_2", rating: 2, emotions: [], memo: ""),
            ])
        #expect(harness.server.serverFeeling(id: "hl_2")?.rating == 2)
        #expect(model.pillarSelection == 2)
        #expect(model.levelName == "머묾")
        #expect(harness.server.serverFeeling(id: "hl_3") == nil)

        // 대조군: 첫 단계도 놓으면 저장한다.
        let lowest = await FeelingStepHarness.appeared(highlightIds: ["hl_2"])

        await lowest.model.release(Fixtures.release(1))

        #expect(lowest.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 1, emotions: [], memo: "")])
        #expect(lowest.model.pillarSelection == 1)
        #expect(lowest.model.levelName == "스쳐 감")
    }

    @Test(
        "SEO-275 V8 칩은 기둥을 놓은 뒤에만 보임. 3에 놓고 위로·감탄을 켜고 위로를 끔 → PUT emotions [comfort] → [comfort, awe] → [awe](rating 3 그대로), 서버 감상 [awe]"
    )
    func emotionChipsSaveAsToggled() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        #expect(model.showsEmotions == false)

        await model.release(Fixtures.release(3))

        #expect(model.showsEmotions)
        #expect(model.isEmotionOn(.comfort) == false)

        await model.toggleEmotion(.comfort)
        await model.toggleEmotion(.awe)

        #expect(model.isEmotionOn(.comfort))
        #expect(model.isEmotionOn(.awe))

        await model.toggleEmotion(.comfort)

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 3, emotions: [], memo: ""),
                FeelingCall(id: "hl_2", rating: 3, emotions: [.comfort], memo: ""),
                FeelingCall(id: "hl_2", rating: 3, emotions: [.comfort, .awe], memo: ""),
                FeelingCall(id: "hl_2", rating: 3, emotions: [.awe], memo: ""),
            ])
        #expect(harness.server.serverFeeling(id: "hl_2")?.emotions == [.awe])
        #expect(model.isEmotionOn(.comfort) == false)
        #expect(model.isEmotionOn(.awe))
    }

    @Test(
        "SEO-275 V9 놓기 전 다음 버튼 없음(다음을 눌러도 그대로), 놓으면 \"다음 문장\" → 둘째 장 \"2 / 2\"는 다시 버튼 없음, 놓으면 \"이번 독서 보기\" → .action(se_1). 대조군: next summary 한 장 → .summary(se_1)"
    )
    func nextButtonAppearsAfterRelease() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        #expect(model.hasReleased == false)
        #expect(model.showsNextButton == false)
        #expect(model.pillarSelection == nil)
        #expect(model.levelName == nil)
        #expect(model.isLast == false)

        model.next()

        #expect(model.index == 0)
        #expect(harness.routes.routes.isEmpty)

        await model.release(Fixtures.release(2))

        #expect(model.hasReleased)
        #expect(model.showsNextButton)
        #expect(model.nextButtonTitle == "다음 문장")

        model.next()

        #expect(model.index == 1)
        #expect(model.currentItem?.id == "hl_3")
        #expect(model.progressText == "2 / 2")
        #expect(model.isLast)
        #expect(model.hasReleased == false)
        #expect(model.showsNextButton == false)
        #expect(model.pillarSelection == nil)
        #expect(harness.routes.routes.isEmpty)

        model.next()

        #expect(model.index == 1)
        #expect(harness.routes.routes.isEmpty)

        await model.release(Fixtures.release(5))

        #expect(model.showsNextButton)
        #expect(model.nextButtonTitle == "이번 독서 보기")

        model.next()

        #expect(harness.routes.routes == [.action(sessionId: "se_1")])
        #expect(harness.server.callCount(.feeling) == 2)

        // 대조군: 끝나고 갈 곳이 요약이면 요약으로.
        let summary = await FeelingStepHarness.appeared(highlightIds: ["hl_2"], next: .summary)

        #expect(summary.model.isLast)
        await summary.model.release(Fixtures.release(3))
        #expect(summary.model.nextButtonTitle == "이번 독서 보기")

        summary.model.next()

        #expect(summary.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test(
        "SEO-275 V10 첫 장 3에 놓고 다음, 둘째 장에서 건너뛰기 → 해보기 제안 .action(se_1), PUT은 hl_2 1번뿐, hl_3·hl_1 감상 없음. 대조군: 아무것도 안 하고 건너뛰기 → PUT 0번, next summary면 .summary"
    )
    func skipSavesNothingMore() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3", "hl_1"])
        let model = harness.model
        await model.release(Fixtures.release(3))
        model.next()
        #expect(model.currentItem?.id == "hl_3")

        model.skip()

        #expect(harness.routes.routes == [.action(sessionId: "se_1")])
        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 3, emotions: [], memo: "")])
        #expect(harness.server.serverFeeling(id: "hl_3") == nil)
        #expect(harness.server.serverFeeling(id: "hl_1") == nil)

        // 대조군: 첫 장에서 바로 건너뛰기.
        let untouched = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])

        untouched.model.skip()

        #expect(untouched.routes.routes == [.action(sessionId: "se_1")])
        #expect(untouched.server.callCount(.feeling) == 0)

        let summary = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"], next: .summary)

        summary.model.skip()

        #expect(summary.routes.routes == [.summary(sessionId: "se_1")])
    }

    @Test(
        "SEO-275 V11 건너뛰기를 두 번 누름, 건너뛴 뒤 다음을 누름 → 경로 1번. 마지막 장에서 놓고 다음 두 번 → 경로 1번"
    )
    func routesOnlyOnce() async throws {
        let skipping = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        await skipping.model.release(Fixtures.release(2))

        skipping.model.skip()
        skipping.model.skip()
        skipping.model.next()

        #expect(skipping.routes.routes == [.action(sessionId: "se_1")])

        let finishing = await FeelingStepHarness.appeared(highlightIds: ["hl_2"])
        await finishing.model.release(Fixtures.release(4))

        finishing.model.next()
        finishing.model.next()
        finishing.model.skip()

        #expect(finishing.routes.routes == [.action(sessionId: "se_1")])
    }
}
