import APIClient
import Testing

@testable import Chaekmeokja

/// 예시 책 체험은 열 때마다 표시한 문장만 고른 처음 모습으로 시작한다.
@MainActor
@Suite
struct ReviewSampleStartTests {
    @Test(
        "서버 draft가 AI 추천 문장만 골라 둔 예시 책 체험을 열면 → 표시한 문장만 고른 채 시작한다. 대조군: 예시 책이 아닌 세션은 draft대로 AI 추천 문장만 고른 채"
    )
    func sampleIgnoresServerDraft() async {
        let draft = ReviewFixtures.draft(selections: [ReviewSampleFixtures.range(3)])

        let sample = ReviewSampleHarness(kind: .sample, marked: 2, recommended: 3, draft: draft)
        await sample.open()
        #expect(sample.selected == [ReviewRange(start: 2, end: 2)])

        // 대조군
        let own = ReviewSampleHarness(kind: .ownBook, marked: 2, recommended: 3, draft: draft)
        await own.open()
        #expect(own.selected == [ReviewRange(start: 3, end: 3)])
    }

    @Test(
        "서버 draft가 문장을 묶고 다른 문장까지 골라 둔 예시 책 체험을 두 번 열어도 → 두 번 다 표시한 문장만 고른 채 시작한다"
    )
    func sampleStartsFreshEveryTime() async {
        let draft = ReviewFixtures.draft(selections: [
            ReviewRange(start: 0, end: 0), ReviewRange(start: 2, end: 3),
        ])

        let first = ReviewSampleHarness(kind: .sample, marked: 2, recommended: 3, draft: draft)
        await first.open()
        #expect(first.selected == [ReviewRange(start: 2, end: 2)])

        let second = ReviewSampleHarness(kind: .sample, marked: 2, recommended: 3, draft: draft)
        await second.open()
        #expect(second.selected == [ReviewRange(start: 2, end: 2)])
    }
}
