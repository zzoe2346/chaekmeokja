import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewSplitTests {
    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    @Test("REV-04 V51 [3,4] 나누기 → {[3,3], [4,4]} 모두 선택. [3,5]에서 4와 5 사이 고르고 완료 → {[3,4], [5,5]}")
    func splitKeepsPiecesSelected() async throws {
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 5)]),
                    ],
                    pollAfterMs: nil
                )))
        let model = harness.model

        await model.onAppear()

        // 2문장 범위: "나누기"로 바로 두 범위
        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4)])
        model.split(Self.range(3, 4), after: [3])

        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 3), Self.range(4, 4)])
        #expect(model.selection(photoId: "ph_1")?.keepCount == 2)
        #expect(model.nextButtonText == "2개 남기고 다음 사진" || model.nextButtonText == "다음 사진")
        // 대조군: 다른 사진은 그대로
        #expect(model.selection(photoId: "ph_2")?.ranges == [Self.range(3, 5)])

        // 3문장 범위: 4와 5 사이를 고르고 완료
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        model.split(Self.range(3, 5), after: [4])

        #expect(model.selection(photoId: "ph_2")?.ranges == [Self.range(3, 4), Self.range(5, 5)])
        #expect(model.selection(photoId: "ph_2")?.keepCount == 2)
        #expect(model.nextButtonText == "2개 남기고 마치기" || model.nextButtonText == "마치기")
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 3), Self.range(4, 4)])
    }

    @Test(
        "REV-05 V52 [3,4]를 나눈 뒤 다시 합치기 → {[3,4]}. 대조군: 나눈 뒤 다음 사진, 다시 돌아옴 → {[3,3], [4,4]}, 합치기 버튼 없음"
    )
    func mergeOnlyBeforeLeavingPhoto() async throws {
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
                        ReviewFixtures.photo(
                            "ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                    ],
                    pollAfterMs: nil
                )))
        let model = harness.model

        await model.onAppear()

        try #require(model.current?.photoId == "ph_1")
        #expect(model.splitOriginals(photoId: "ph_1") == [])
        model.split(Self.range(3, 4), after: [3])
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 3), Self.range(4, 4)])

        // 나눈 자리에 "나눴어요"와 "다시 합치기"
        #expect(model.splitOriginals(photoId: "ph_1") == [Self.range(3, 4)])
        model.merge(Self.range(3, 4))

        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4)])
        #expect(model.selection(photoId: "ph_1")?.keepCount == 1)
        #expect(model.splitOriginals(photoId: "ph_1") == [])

        // 대조군: 나눈 뒤 다음 사진, 다시 돌아옴 → 범위만 남고 합치기 없음
        model.split(Self.range(3, 4), after: [3])
        try #require(model.splitOriginals(photoId: "ph_1") == [Self.range(3, 4)])
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        model.showPrevious()
        try #require(model.current?.photoId == "ph_1")

        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 3), Self.range(4, 4)])
        #expect(model.splitOriginals(photoId: "ph_1") == [])
    }
}
