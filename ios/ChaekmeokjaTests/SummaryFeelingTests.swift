import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서를 마친 뒤 방금 남긴 문장의 감상을 묻는 단계(SEO-208): 열기, 문장마다 저장, 건너뛰기, 밀어 닫기, 문장 0개.
@MainActor
@Suite
struct SummaryFeelingTests {
    private typealias Fixtures = SummaryFeelingFixtures
    private typealias Item = SummaryModel.FeelingItem

    @Test(
        "SEO-208 V1 저장 2개, 이 책 목록(최신순) hl_3·hl_2·hl_1 → 요약 닫기 뒤 같은 시트에 감상 단계, 문장 hl_2·hl_3(저장 순서), 첫 칸 hl_2, 세션 화면은 안 닫힘. 대조군: 닫기 전에는 시트 없음"
    )
    func confirmOpensFeelingStep() async throws {
        let harness = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        let model = harness.model

        #expect(harness.sessionAPI.calls == ["se_1"])
        #expect(harness.highlightsAPI.calls == [SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil)])
        let sessionIndex = try #require(harness.log.index(of: "GET /sessions/se_1"))
        let listIndex = try #require(harness.log.index(of: "GET /highlights"))
        #expect(sessionIndex < listIndex)
        #expect(
            model.feelingItems == [
                Item(id: "hl_2", text: "작은 습관이 큰 차이를 만든다"),
                Item(id: "hl_3", text: "새는 알에서 나오려고 투쟁한다"),
            ])
        // 대조군: 요약을 닫기 전에는 끝 시트가 없다.
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(model.currentFeelingEditor == nil)

        model.confirm()

        #expect(model.endStep == .feeling(index: 0))
        #expect(model.isEndSheetPresented)
        #expect(model.currentFeelingEditor?.highlightId == "hl_2")
        #expect(model.endStepIndex == 0)
        #expect(model.endStepCount == 2)
        #expect(harness.closes.notices.isEmpty)
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-208 V2 hl_2에 울림 4·위로·한 줄 감상 → PUT 세 번(마지막 4, [comfort], 글), 다음 문장 → 같은 시트 hl_3 빈 감상, 울림 2·글 → 다 했어요로 시트 닫힘. 세션 화면은 시트가 닫힌 뒤에 닫힘",
        .timeLimit(.minutes(1))
    )
    func savesFeelingPerSentence() async throws {
        let harness = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        let model = harness.model
        model.confirm()

        let first = try #require(model.currentFeelingEditor)
        #expect(first.highlightId == "hl_2")
        await first.selectRating(4)
        await first.toggleEmotion(.comfort)
        try #require(model.currentFeelingEditor).setMemo("첫 문장의 감상")
        #expect(harness.server.callCount(.feeling) == 2)

        await model.nextFeeling()

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: ""),
                FeelingCall(id: "hl_2", rating: 4, emotions: [.comfort], memo: ""),
                FeelingCall(id: "hl_2", rating: 4, emotions: [.comfort], memo: "첫 문장의 감상"),
            ])
        #expect(harness.server.serverFeeling(id: "hl_2")?.memo == "첫 문장의 감상")
        #expect(model.endStep == .feeling(index: 1))
        #expect(model.isEndSheetPresented)
        #expect(model.endStepIndex == 1)
        let second = try #require(model.currentFeelingEditor)
        #expect(second.highlightId == "hl_3")
        #expect(second.value == FeelingEditor.Value(rating: nil, emotions: [], memo: ""))
        #expect(harness.closes.notices.isEmpty)

        await second.selectRating(2)
        try #require(model.currentFeelingEditor).setMemo("둘째 문장의 감상")
        await model.nextFeeling()

        #expect(
            Array(harness.server.feelingCalls.dropFirst(3)) == [
                FeelingCall(id: "hl_3", rating: 2, emotions: [], memo: ""),
                FeelingCall(id: "hl_3", rating: 2, emotions: [], memo: "둘째 문장의 감상"),
            ])
        #expect(harness.server.serverFeeling(id: "hl_3")?.rating == 2)
        #expect(harness.server.serverFeeling(id: "hl_3")?.memo == "둘째 문장의 감상")
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(model.currentFeelingEditor == nil)
        // 시트가 다 닫히기 전에는 세션 화면을 닫지 않는다.
        #expect(harness.closes.notices.isEmpty)

        model.endSheetDidDismiss()

        #expect(harness.closes.notices == [nil])
    }

    @Test(
        "SEO-208 V3 저장 3개, 첫 쪽 hl_3·hl_2와 nextCursor c2 → 다음 쪽도 받아 hl_1·hl_2·hl_3. 대조군: 저장 2개면 첫 쪽만(목록 1번), hl_2·hl_3"
    )
    func loadsNextPageWhenShort() async throws {
        let firstPage = Fixtures.page([Fixtures.hl3, Fixtures.hl2], next: "c2")
        let morePages: [String: Result<HighlightPage, APIError>] = ["c2": .success(Fixtures.page([Fixtures.hl1]))]

        let three = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 3), firstPage: .success(firstPage), morePages: morePages)

        #expect(
            three.highlightsAPI.calls == [
                SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil),
                SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: "c2"),
            ])
        #expect(three.model.feelingItems.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        three.model.confirm()
        #expect(three.model.endStepCount == 3)
        #expect(three.model.currentFeelingEditor?.highlightId == "hl_1")

        let two = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2), firstPage: .success(firstPage), morePages: morePages)

        #expect(two.highlightsAPI.calls == [SummaryFeelingListCall(bookId: "bk_7", query: nil, cursor: nil)])
        #expect(two.model.feelingItems.map(\.id) == ["hl_2", "hl_3"])
    }

    @Test(
        "SEO-208 V4 감상 칸의 감정은 정해진 8개(위로 깨달음 공감 설렘 감탄 반성 의문 결심), 한 줄 감상 상한은 app-config 10 → 11자는 앞 10자, PUT 0번. 대조군: 설정 없음 → 상한 nil, 600자 그대로"
    )
    func feelingStepUsesFixedEmotionsAndConfigLimit() async throws {
        let harness = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2), config: Fixtures.config(feelingMemoMaxLength: 10))
        harness.model.confirm()
        let editor = try #require(harness.model.currentFeelingEditor)

        #expect(
            editor.emotionChoices == [
                .comfort, .insight, .empathy, .excitement, .awe, .reflection, .question, .resolve,
            ])
        #expect(
            editor.emotionChoices.map { FeelingCopy.emotionTitle($0) } == [
                "위로", "깨달음", "공감", "설렘", "감탄", "반성", "의문", "결심",
            ])
        #expect(editor.memoMaxLength == 10)
        editor.setMemo("가나다라마바사아자차카")
        let clamped = try #require(harness.model.currentFeelingEditor)
        #expect(clamped.value.memo == "가나다라마바사아자차")
        #expect(harness.server.callCount(.feeling) == 0)

        let unknown = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2), config: nil)
        unknown.model.confirm()
        let open = try #require(unknown.model.currentFeelingEditor)

        #expect(open.memoMaxLength == nil)
        open.setMemo(String(repeating: "가", count: 600))
        let unclamped = try #require(unknown.model.currentFeelingEditor)
        #expect(unclamped.value.memo.unicodeScalars.count == 600)
    }

    @Test(
        "SEO-208 V5 한 줄 감상을 쓰다 건너뛰기 → PUT 0번, 시트 닫힘, 세션 화면은 시트가 닫힌 뒤에 닫힘. 대조군: 같은 글로 다음 문장 → PUT 1번 (hl_2, nil, [], 글)"
    )
    func skipSavesNothing() async throws {
        let skipping = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        skipping.model.confirm()
        try #require(skipping.model.currentFeelingEditor).setMemo("쓰다 만 감상")

        skipping.model.skipFeelings()
        await ActionSuggestWaiting.settle()

        #expect(skipping.server.callCount(.feeling) == 0)
        #expect(skipping.server.serverFeeling(id: "hl_2") == nil)
        #expect(skipping.server.serverFeeling(id: "hl_3") == nil)
        #expect(skipping.model.endStep == nil)
        #expect(skipping.model.isEndSheetPresented == false)
        #expect(skipping.closes.notices.isEmpty)

        skipping.model.endSheetDidDismiss()

        #expect(skipping.closes.notices == [nil])

        // 대조군: 넘기지 않고 다음 문장으로 가면 쓴 글을 저장한다.
        let next = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        next.model.confirm()
        try #require(next.model.currentFeelingEditor).setMemo("쓰다 만 감상")

        await next.model.nextFeeling()

        #expect(next.server.feelingCalls == [FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "쓰다 만 감상")])
        #expect(next.model.endStep == .feeling(index: 1))
    }

    @Test(
        "SEO-208 V6 hl_2에 글 쓰고 다음, hl_3에 글 쓰고 시트를 밀어 닫음 → PUT 2번(쓴 글 그대로), 시트 닫힘, 닫힌 뒤 세션 화면 닫힘. 대조군: 안 쓰고 밀어 닫음 → PUT 0번"
    )
    func dismissSavesWrittenMemo() async throws {
        let harness = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        let model = harness.model
        model.confirm()
        try #require(model.currentFeelingEditor).setMemo("첫 글")
        await model.nextFeeling()
        try #require(model.currentFeelingEditor).setMemo("밀어 닫기 전에 쓴 글")

        await model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: nil, emotions: [], memo: "첫 글"),
                FeelingCall(id: "hl_3", rating: nil, emotions: [], memo: "밀어 닫기 전에 쓴 글"),
            ])
        #expect(harness.server.serverFeeling(id: "hl_3")?.memo == "밀어 닫기 전에 쓴 글")
        #expect(model.endStep == nil)
        #expect(model.isEndSheetPresented == false)
        #expect(harness.closes.notices.isEmpty)

        model.endSheetDidDismiss()

        #expect(harness.closes.notices == [nil])

        let blank = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        blank.model.confirm()

        await blank.model.dismissEndSheet()
        await ActionSuggestWaiting.settle()

        #expect(blank.server.callCount(.feeling) == 0)
        #expect(blank.model.isEndSheetPresented == false)
        #expect(blank.closes.notices.isEmpty)
    }

    @Test(
        "SEO-208 V7 저장 0개 → 문장 목록 0번, 감상 단계 없이 요약 닫기가 바로 세션 화면을 닫음. 대조군: 저장 2개면 목록 1번, 요약 닫기 뒤 감상 단계(세션 화면 안 닫힘)"
    )
    func zeroSavedSkipsFeelingStep() async throws {
        let zero = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 0))

        #expect(zero.highlightsAPI.calls.isEmpty)
        #expect(zero.model.feelingItems.isEmpty)

        zero.model.confirm()

        #expect(zero.closes.notices == [nil])
        #expect(zero.model.endStep == nil)
        #expect(zero.model.isEndSheetPresented == false)

        let two = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))

        #expect(two.highlightsAPI.calls.count == 1)

        two.model.confirm()

        #expect(two.closes.notices.isEmpty)
        #expect(two.model.endStep == .feeling(index: 0))
    }

    @Test(
        "SEO-208 V8 저장 2개인데 문장 목록 500 또는 세션 GET 실패 → 감상 단계 없이 요약 닫기가 바로 세션 화면을 닫음(세션 실패면 목록 0번). 대조군: 목록 200이면 감상 단계"
    )
    func listFailureSkipsFeelingStep() async throws {
        let brokenList = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2), firstPage: .failure(Fixtures.serverError))

        #expect(brokenList.highlightsAPI.calls.count == 1)
        #expect(brokenList.model.feelingItems.isEmpty)

        brokenList.model.confirm()

        #expect(brokenList.closes.notices == [nil])
        #expect(brokenList.model.isEndSheetPresented == false)

        let noSession = await SummaryFeelingHarness.appeared(
            summary: Fixtures.summary(savedCount: 2), session: [.failure(Fixtures.offline)])

        #expect(noSession.highlightsAPI.calls.isEmpty)
        #expect(noSession.model.feelingItems.isEmpty)

        noSession.model.confirm()

        #expect(noSession.closes.notices == [nil])
        #expect(noSession.model.isEndSheetPresented == false)

        let working = await SummaryFeelingHarness.appeared(summary: Fixtures.summary(savedCount: 2))
        working.model.confirm()

        #expect(working.closes.notices.isEmpty)
        #expect(working.model.isEndSheetPresented)
    }
}
