import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct AIFixTests {
    private typealias Fixtures = HighlightDetailFixtures

    /// `suggestion`이면 바뀐 곳과 고친 글을, 아니면 nil.
    private func suggestion(_ state: HighlightDetailModel.AIFixState) -> (TextDiff.Result, String)? {
        if case .suggestion(let diff, let suggestedText) = state {
            return (diff, suggestedText)
        }
        return nil
    }

    private func texts(_ segments: [TextDiff.Segment], _ kind: TextDiff.Kind) -> [String] {
        segments.filter { (segment: TextDiff.Segment) in segment.kind == kind }.map(\.text)
    }

    private func joined(_ segments: [TextDiff.Segment]) -> String {
        segments.map(\.text).joined()
    }

    @Test("MY-05 V29 누름 → ai-correction 1번, 도는 중 다시 누름 → 합 1번. 대조군: 결과 시트를 닫고 다시 누름 → 합 2번")
    func callsAICorrectionOncePerOpen() async throws {
        let harness = AIFixHarness(
            detail: Fixtures.detail(id: "hl_1", text: "생각을 다시 시자하게"),
            editAPI: AIFixFakeHighlightAPI(
                corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))],
                holdFirstCorrection: true
            )
        )
        await harness.model.onAppear()

        let first = Task { await harness.model.startAIFix() }
        await harness.waitForCorrectionCalls(1)

        #expect(harness.model.isAIFixSheetPresented)
        #expect(harness.model.aiFixState == .loading)
        #expect(harness.editAPI.correctionIDs == ["hl_1"])

        // 도는 중 다시 누름 → 합 1번
        await harness.model.startAIFix()
        #expect(harness.editAPI.correctionCount == 1)

        harness.editAPI.releaseCorrection()
        await first.value
        #expect(harness.editAPI.correctionCount == 1)
        #expect(suggestion(harness.model.aiFixState)?.1 == "생각을 다시 시작하게")

        // 대조군: 시트를 닫고 다시 누름 → 합 2번
        harness.model.cancelAIFix()
        #expect(!harness.model.isAIFixSheetPresented)

        await harness.model.startAIFix()

        #expect(harness.editAPI.correctionIDs == ["hl_1", "hl_1"])
        #expect(harness.model.isAIFixSheetPresented)
        #expect(suggestion(harness.model.aiFixState)?.1 == "생각을 다시 시작하게")
        #expect(harness.editAPI.editCount == 0)
    }

    @Test(
        "MY-05 V30 changed true, 지금 \"생각을 다시 시자하게\", 결과 \"생각을 다시 시작하게\" → \"1곳 바뀜\", 지운 글자 \"자\", 더한 글자 \"작\" / 두 곳이 떨어져 바뀜 → \"2곳 바뀜\" / 앞에 글자만 더함 → \"1곳 바뀜\""
    )
    func countsChangedPlaces() async throws {
        // 한 글자 바뀜
        let one = TextDiff.compare("생각을 다시 시자하게", "생각을 다시 시작하게")
        #expect(one.changeCount == 1)
        #expect(texts(one.old, .removed) == ["자"])
        #expect(texts(one.new, .added) == ["작"])
        #expect(texts(one.old, .added).isEmpty)
        #expect(texts(one.new, .removed).isEmpty)
        #expect(joined(one.old) == "생각을 다시 시자하게")
        #expect(joined(one.new) == "생각을 다시 시작하게")

        // 화면 모델: "1곳 바뀜"
        let harness = AIFixHarness(
            detail: Fixtures.detail(text: "생각을 다시 시자하게"),
            editAPI: AIFixFakeHighlightAPI(corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))])
        )
        await harness.model.onAppear()
        await harness.model.startAIFix()

        let shown = try #require(suggestion(harness.model.aiFixState))
        #expect(shown.0 == one)
        #expect(shown.1 == "생각을 다시 시작하게")
        #expect(harness.model.aiFixChangeText == "1곳 바뀜")

        // 두 곳이 떨어져 바뀜 → 2곳
        let two = TextDiff.compare("시자하는 습과", "시작하는 습관")
        #expect(two.changeCount == 2)
        #expect(texts(two.old, .removed) == ["자", "과"])
        #expect(texts(two.new, .added) == ["작", "관"])
        #expect(joined(two.old) == "시자하는 습과")
        #expect(joined(two.new) == "시작하는 습관")

        let twoHarness = AIFixHarness(
            detail: Fixtures.detail(text: "시자하는 습과"),
            editAPI: AIFixFakeHighlightAPI(corrections: [.success(AIFixFixtures.suggestion("시작하는 습관"))])
        )
        await twoHarness.model.onAppear()
        await twoHarness.model.startAIFix()
        #expect(twoHarness.model.aiFixChangeText == "2곳 바뀜")

        // 앞에 글자만 더함 → 1곳
        let prefix = TextDiff.compare("습관", "작은 습관")
        #expect(prefix.changeCount == 1)
        #expect(texts(prefix.old, .removed).isEmpty)
        #expect(texts(prefix.new, .added) == ["작은 "])
        #expect(joined(prefix.old) == "습관")
        #expect(joined(prefix.new) == "작은 습관")
    }

    @Test(
        "MY-05 V31 \"적용\" → PATCH 본문 editedText = suggestedText, editMethod \"ai\", 200 → 상세 글 바뀜, .edited 1번 / \"취소\" → PATCH 0번, 상세 그대로"
    )
    func appliesOrCancelsSuggestion() async throws {
        let response = Fixtures.detail(id: "hl_1", text: "생각을 다시 시작하게", page: 132)
        let harness = AIFixHarness(
            detail: Fixtures.detail(id: "hl_1", text: "생각을 다시 시자하게", page: 132),
            editAPI: AIFixFakeHighlightAPI(
                corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))],
                edits: [.success(response)]
            )
        )
        await harness.model.onAppear()
        await harness.model.startAIFix()
        #expect(suggestion(harness.model.aiFixState) != nil)

        await harness.model.applyAIFix()

        #expect(harness.editAPI.editCalls == [AIFixEditCall(id: "hl_1", text: "생각을 다시 시작하게", method: .ai)])
        #expect(!harness.model.isAIFixSheetPresented)
        #expect(harness.model.detail == response)
        #expect(harness.model.detail?.text == "생각을 다시 시작하게")
        #expect(harness.model.aiFixApplyError == nil)
        #expect(harness.recorder.changes == [.edited(id: "hl_1", text: "생각을 다시 시작하게", page: 132)])

        // "취소" → PATCH 0번, 상세 그대로
        let canceled = AIFixHarness(
            detail: Fixtures.detail(id: "hl_1", text: "생각을 다시 시자하게", page: 132),
            editAPI: AIFixFakeHighlightAPI(
                corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))],
                edits: [.success(response)]
            )
        )
        await canceled.model.onAppear()
        await canceled.model.startAIFix()
        #expect(canceled.model.isAIFixSheetPresented)

        canceled.model.cancelAIFix()

        #expect(!canceled.model.isAIFixSheetPresented)
        #expect(canceled.editAPI.editCount == 0)
        #expect(canceled.model.detail?.text == "생각을 다시 시자하게")
        #expect(canceled.recorder.changes.isEmpty)
    }

    @Test("MY-05 V63 \"적용\" 응답 전 두 번 → PATCH 1번. 대조군: 연결 실패 뒤 다시 적용 → 합 2번")
    func blocksDoubleApply() async throws {
        let response = Fixtures.detail(id: "hl_1", text: "생각을 다시 시작하게", page: 132)
        let held = AIFixHarness(
            detail: Fixtures.detail(id: "hl_1", text: "생각을 다시 시자하게", page: 132),
            editAPI: AIFixFakeHighlightAPI(
                corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))],
                edits: [.success(response)],
                holdFirstEdit: true
            )
        )
        await held.model.onAppear()
        await held.model.startAIFix()

        let first = Task { await held.model.applyAIFix() }
        await held.waitForEditCalls(1)
        await held.model.applyAIFix()
        #expect(held.editAPI.editCount == 1)

        held.editAPI.releaseEdit()
        await first.value
        #expect(held.editAPI.editCount == 1)
        #expect(held.recorder.changes == [.edited(id: "hl_1", text: "생각을 다시 시작하게", page: 132)])

        // 대조군: 연결 실패 뒤 다시 적용 → 합 2번
        let offline = AIFixHarness(
            detail: Fixtures.detail(id: "hl_1", text: "생각을 다시 시자하게", page: 132),
            editAPI: AIFixFakeHighlightAPI(
                corrections: [.success(AIFixFixtures.suggestion("생각을 다시 시작하게"))],
                edits: [.failure(AIFixFixtures.offline), .success(response)]
            )
        )
        await offline.model.onAppear()
        await offline.model.startAIFix()

        await offline.model.applyAIFix()

        #expect(offline.editAPI.editCount == 1)
        #expect(offline.model.aiFixApplyError == "인터넷에 연결되어 있지 않아요")
        #expect(offline.model.isAIFixSheetPresented)
        #expect(offline.model.detail?.text == "생각을 다시 시자하게")
        #expect(offline.recorder.changes.isEmpty)

        await offline.model.applyAIFix()

        #expect(
            offline.editAPI.editCalls == [
                AIFixEditCall(id: "hl_1", text: "생각을 다시 시작하게", method: .ai),
                AIFixEditCall(id: "hl_1", text: "생각을 다시 시작하게", method: .ai),
            ])
        #expect(!offline.model.isAIFixSheetPresented)
        #expect(offline.model.detail?.text == "생각을 다시 시작하게")
        #expect(offline.recorder.changes.count == 1)
    }

    @Test(
        "MY-05 V32 changed false → \"고칠 곳을 찾지 못했어요\", 적용 버튼 없음 / 429 → \"오늘은 AI로 고치기를 다 썼어요. 내일 다시 해 주세요\" / 503 → \"지금은 AI로 고칠 수 없어요. 잠시 뒤에 다시 해 주세요\" / 연결 실패 → \"인터넷에 연결되어 있지 않아요\". 넷 다 PATCH 0번"
    )
    func showsNoChangeAndFailures() async throws {
        let cases: [(Result<AICorrection, APIError>, HighlightDetailModel.AIFixState)] = [
            (.success(AIFixFixtures.unchanged("생각을 다시 시작하게")), .noChange),
            (.failure(AIFixFixtures.rateLimited), .failed("오늘은 AI로 고치기를 다 썼어요. 내일 다시 해 주세요")),
            (.failure(AIFixFixtures.unavailable), .failed("지금은 AI로 고칠 수 없어요. 잠시 뒤에 다시 해 주세요")),
            (.failure(AIFixFixtures.offline), .failed("인터넷에 연결되어 있지 않아요")),
        ]

        for (result, expected) in cases {
            let harness = AIFixHarness(
                detail: Fixtures.detail(text: "생각을 다시 시작하게"),
                editAPI: AIFixFakeHighlightAPI(
                    corrections: [result],
                    edits: [.success(Fixtures.detail(text: "바뀌면 안 되는 글"))]
                )
            )
            await harness.model.onAppear()

            await harness.model.startAIFix()

            #expect(harness.editAPI.correctionCount == 1)
            #expect(harness.model.isAIFixSheetPresented)
            #expect(harness.model.aiFixState == expected)
            // 적용 버튼 없음: 고친 결과가 없고 "N곳 바뀜"도 없다
            #expect(suggestion(harness.model.aiFixState) == nil)
            #expect(harness.model.aiFixChangeText == nil)

            await harness.model.applyAIFix()

            #expect(harness.editAPI.editCount == 0)
            #expect(harness.model.detail?.text == "생각을 다시 시작하게")
            #expect(harness.recorder.changes.isEmpty)
        }
    }
}
