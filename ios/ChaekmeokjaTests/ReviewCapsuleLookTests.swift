import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08)의 "묶기"·"나누기" 캡슐이 같은 모양인지 본다(`2026-11-17-ios-review-grouping` 단위 2).
/// 접힌 목록의 나누기·묶기를 모델 값으로 본다.
@MainActor
@Suite
struct ReviewCapsuleLookTests {
    // MARK: - 접힌 목록의 나누기·묶기

    @Test(
        "REV-04 V7 접힌 목록: 표시 [3,5]를 3 뒤에서 나눔 → {[3,3], [4,5]}, ReviewJoin.shows true / join([3,3], [4,5]) → {[3,5]}"
    )
    func collapsedCutThenJoin() async throws {
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 5)])
                    ],
                    pollAfterMs: nil
                )),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences(marked: [3, 4, 5]))))
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])

        model.cut(Self.range(3, 5), after: 3)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 3), Self.range(4, 5)])

        // 접힌 목록에서 나뉜 두 줄이 이웃으로 서 있고, 그 두 줄의 값으로 묶기 칸이 보인다.
        let rows = model.rows
        let left = try #require(rows.firstIndex { $0.range == Self.range(3, 3) }, "[3,3] 줄이 없다")
        try #require(left + 1 < rows.count, "[3,3] 뒤에 줄이 없다")
        let right = rows[left + 1]
        #expect(right.range == Self.range(4, 5))
        #expect(rows[left].isSelected == true)
        #expect(right.isSelected == true)
        #expect(
            ReviewJoin.shows(
                left: rows[left].range, leftSelected: rows[left].isSelected, right: right.range,
                rightSelected: right.isSelected) == true)

        model.join(Self.range(3, 3), Self.range(4, 5))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])
    }

    // MARK: - 모델 준비

    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }
}
