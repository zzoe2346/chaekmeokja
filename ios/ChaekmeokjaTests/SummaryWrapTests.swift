import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 끝 요약을 위로 넘기는 결산 장(SEO-278): 장 순서, 진행 막대, 햅틱, 읽은 시간, 울림, 인생문장, 해보기, 마치기.
@MainActor
@Suite
struct SummaryWrapTests {
    private typealias Fixtures = SummaryWrapFixtures
    private typealias Item = SummaryModel.FeelingItem

    /// 지난 문장 하나와 이번 독서 문장 5개(울림 3, 5, 없음, 5, 1).
    private static var allSentences: [SummaryWrapSentence] {
        [Fixtures.older] + Fixtures.thisSession
    }

    @Test(
        "SEO-278 V1 문장 5개·해보기 2개 → 장 time·levels·life·actions, 처음 time, 막대 [참,거짓,거짓,거짓], 햅틱 0. levels로 넘기면 막대 둘째까지·햅틱 1, 같은 장·nil은 그대로, life 햅틱 2, actions면 막대 다 참·햅틱 3, time으로 돌아가면 햅틱 4"
    )
    func pagesMoveOneByOne() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        let model = harness.model

        #expect(model.wrapPages == [.time, .levels, .life, .actions])
        #expect(model.currentPage == .time)
        #expect(model.progressFilled == [true, false, false, false])
        #expect(model.pageFeedbackCount == 0)

        model.showPage(.levels)

        #expect(model.currentPage == .levels)
        #expect(model.progressFilled == [true, true, false, false])
        #expect(model.pageFeedbackCount == 1)

        // 같은 장에 다시 멈추거나 nil이면 그대로.
        model.showPage(.levels)
        model.showPage(nil)

        #expect(model.currentPage == .levels)
        #expect(model.progressFilled == [true, true, false, false])
        #expect(model.pageFeedbackCount == 1)

        model.showPage(.life)

        #expect(model.progressFilled == [true, true, true, false])
        #expect(model.pageFeedbackCount == 2)

        model.showPage(.actions)

        #expect(model.currentPage == .actions)
        #expect(model.progressFilled == [true, true, true, true])
        #expect(model.pageFeedbackCount == 3)

        model.showPage(.time)

        #expect(model.currentPage == .time)
        #expect(model.progressFilled == [true, false, false, false])
        #expect(model.pageFeedbackCount == 4)
    }

    @Test(
        "SEO-278 V2 readSeconds 3480 → readMinutes 58, 처음 보이는 숫자 0, 세어 올리기가 끝나면 58. 59초 → 0, 119초 → 1(버림)",
        .timeLimit(.minutes(1))
    )
    func countsUpReadMinutes() async {
        let harness = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 3480))
        let model = harness.model

        #expect(model.readMinutes == 58)
        #expect(model.shownMinutes == 0)

        await model.countUpMinutes()

        #expect(model.shownMinutes == 58)

        let under = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 59))
        let justOver = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 119))

        #expect(under.model.readMinutes == 0)
        #expect(justOver.model.readMinutes == 1)
    }

    @Test("SEO-278 V3 58분까지 세는 값 → 첫 값 0, 마지막 값 58, 줄지 않음. 0분 → 0에서 시작해 0에서 끝남")
    func countStepsClimbFromZero() {
        let steps = SummaryModel.countSteps(to: 58)

        #expect(steps.first == 0)
        #expect(steps.last == 58)
        #expect(steps == steps.sorted())
        #expect(steps.count > 1)

        let zero = SummaryModel.countSteps(to: 0)

        #expect(zero.first == 0)
        #expect(zero.last == 0)
    }

    @Test(
        "SEO-278 V4 이번 독서 문장 5개 울림 3·5·없음·5·1, 지난 문장 울림 5 → 울림 막대 [1,0,1,0,2], 울림 장과 인생문장 장 있음. 대조군: 남긴 문장 0개면 막대 모두 0, 장 time·actions뿐"
    )
    func levelCountsFromThisSession() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)

        #expect(harness.model.feelingItems.map(\.id) == ["hl_a", "hl_b", "hl_c", "hl_d", "hl_e"])
        #expect(harness.model.levelCounts == [1, 0, 1, 0, 2])
        #expect(harness.model.wrapPages.contains(.levels))
        #expect(harness.model.wrapPages.contains(.life))

        // 대조군: 이번 독서에 남긴 문장이 없다.
        let none = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 0, actions: Fixtures.twoActions), sentences: Self.allSentences)

        #expect(none.model.feelingItems.isEmpty)
        #expect(none.model.levelCounts == [0, 0, 0, 0, 0])
        #expect(none.model.wrapPages == [.time, .actions])
        #expect(none.model.progressFilled == [true, false])
        #expect(none.model.lifeSentence == nil)
        #expect(none.model.lifeSentenceRating == nil)
        #expect(none.model.isLifeSentenceGold == false)
    }

    @Test(
        "SEO-278 V5 울림 5인 문장이 둘(hl_b 먼저, hl_d 나중) → 인생문장은 hl_b, 울림 5, 금색 테두리. 지난 독서의 울림 5 문장은 고르지 않음. 대조군: 가장 높은 울림이 4면 그 문장, 금색 아님"
    )
    func lifeSentenceIsHighestFirstSaved() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5), sentences: Self.allSentences)

        #expect(harness.model.lifeSentence == Item(id: "hl_b", text: "먼저 남긴 울림 5"))
        #expect(harness.model.lifeSentenceRating == 5)
        #expect(harness.model.isLifeSentenceGold)

        // 대조군: 울림 2·4·4 → 먼저 남긴 울림 4, 금색 아님.
        let four = [
            SummaryWrapSentence(id: "hl_p", text: "울림 2 문장", savedAt: "2026-11-27T11:00:00Z", rating: 2),
            SummaryWrapSentence(id: "hl_q", text: "먼저 남긴 울림 4", savedAt: "2026-11-27T11:10:00Z", rating: 4),
            SummaryWrapSentence(id: "hl_r", text: "나중에 남긴 울림 4", savedAt: "2026-11-27T11:20:00Z", rating: 4),
        ]
        let notGold = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 3), sentences: [Fixtures.older] + four)

        #expect(notGold.model.lifeSentence == Item(id: "hl_q", text: "먼저 남긴 울림 4"))
        #expect(notGold.model.lifeSentenceRating == 4)
        #expect(notGold.model.isLifeSentenceGold == false)
        #expect(notGold.model.levelCounts == [0, 1, 0, 2, 0])
    }

    @Test(
        "SEO-278 V6 해보기 2개 → 마지막 장 actions, 해보기 ac_1·ac_2. 대조군: 해보기 0개면 장 time·levels·life, actions 없음"
    )
    func actionsPageOnlyWithActions() async {
        let withActions = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)

        #expect(withActions.model.wrapPages.last == .actions)
        #expect(withActions.model.actions.map(\.id) == ["ac_1", "ac_2"])

        let noActions = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5), sentences: Self.allSentences)

        #expect(noActions.model.wrapPages == [.time, .levels, .life])
        #expect(noActions.model.progressFilled == [true, false, false])
        #expect(noActions.model.wrapPages.contains(.actions) == false)

        // 문장도 해보기도 없으면 읽은 시간 장 하나.
        let onlyTime = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 0), sentences: Self.allSentences)

        #expect(onlyTime.model.wrapPages == [.time])
        #expect(onlyTime.model.progressFilled == [true])
    }

    @Test(
        "SEO-278 V7 \"마치기\"를 어느 장에서 누르든 알림 묻기 없음 → 세션 화면 닫힘, 끝 시트 없음. 대조군: 알림 묻기 있음 → 끝 시트가 알림 묻기, 아직 안 닫힘"
    )
    func confirmClosesFromAnyPage() async {
        #expect(SummaryModel.confirmTitle == "마치기")

        let first = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)

        #expect(first.model.currentPage == .time)

        first.model.confirm()

        #expect(first.closes.notices == [nil])
        #expect(first.model.isEndSheetPresented == false)

        let last = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        last.model.showPage(.actions)

        last.model.confirm()

        #expect(last.closes.notices == [nil])
        #expect(last.model.isEndSheetPresented == false)

        // 대조군: 물어야 할 때만 끝 시트로 알림을 묻는다.
        let asking = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions, askNotification: true),
            sentences: Self.allSentences)
        asking.model.showPage(.actions)

        asking.model.confirm()

        #expect(asking.model.endStep == .notify)
        #expect(asking.model.isEndSheetPresented)
        #expect(asking.closes.notices.isEmpty)
    }

    @Test(
        "SEO-278 V8 앱 카탈로그 summary. 키의 ko 값 → \"지난번\"·\"보다\" 비교 문구 없음. 대조군: summary. 키를 읽고 summary.dismiss는 \"마치기\""
    )
    func noComparisonCopy() throws {
        let catalog = try CopySupport.loadCatalog()
        let summaryValues = catalog.koValues.filter { $0.key.hasPrefix("summary.") }

        // 대조군: 요약 키를 실제로 읽는다.
        #expect(summaryValues["summary.dismiss"] == ["마치기"])
        #expect(summaryValues.count > 10)

        let comparing = summaryValues.filter { _, values in
            values.contains { $0.contains("지난번") || $0.contains("보다") }
        }
        #expect(comparing.isEmpty)
    }
}
