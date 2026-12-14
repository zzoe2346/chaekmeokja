import APIClient
import Testing

@testable import Chaekmeokja

/// 홈 체험 카드로 연 연습 자리: 서버에 저장·마치기를 보내지 않고 닫는다.
@MainActor
@Suite
struct ReviewPracticeTests {
    @Test(
        "연습 자리에서 고른 것을 바꾸고 마치는 자리(닫기)를 누르면 → 저장 0번, 마치기 0번, 닫힘 1번, 결산으로 가지 않는다. 대조군: 연습이 아닌 예시 책 체험은 저장하고 마치기 1번 뒤 결산으로"
    )
    func practiceCompleteOnlyCloses() async {
        let practice = ReviewSampleHarness(kind: .practice)
        await practice.open()
        #expect(practice.model.isPractice)
        practice.model.toggle(ReviewRange(start: 3, end: 3))

        await practice.model.complete()

        #expect(practice.saveAPI.drafts.isEmpty)
        #expect(practice.saveAPI.finishCount == 0)
        #expect(practice.closes.count == 1)
        #expect(practice.routes.routes.isEmpty)

        // 대조군
        let sample = ReviewSampleHarness(kind: .sample)
        await sample.open()
        #expect(!sample.model.isPractice)
        sample.model.toggle(ReviewRange(start: 3, end: 3))

        await sample.model.complete()

        #expect(sample.saveAPI.drafts.count == 1)
        #expect(sample.saveAPI.finishCount == 1)
        #expect(sample.closes.count == 0)
        #expect(sample.routes.routes == [.summary(sessionId: "ss_sample")])
    }

    @Test(
        "연습 자리에서 고른 것을 바꾸고 ✕(closeReview)를 누르면 → 저장 0번, 마치기 0번, 닫힘 1번. 대조군: 예시 책이 아닌 세션은 저장 1번 뒤 닫힘 1번"
    )
    func practiceCloseDoesNotSave() async {
        let practice = ReviewSampleHarness(kind: .practice)
        await practice.open()
        practice.model.toggle(ReviewRange(start: 3, end: 3))

        await practice.model.closeReview()

        #expect(practice.saveAPI.drafts.isEmpty)
        #expect(practice.saveAPI.finishCount == 0)
        #expect(practice.closes.count == 1)

        // 대조군
        let own = ReviewSampleHarness(kind: .ownBook)
        await own.open()
        own.model.toggle(ReviewRange(start: 3, end: 3))

        await own.model.closeReview()

        #expect(own.saveAPI.drafts.count == 1)
        #expect(own.saveAPI.finishCount == 0)
        #expect(own.closes.count == 1)
    }
}
