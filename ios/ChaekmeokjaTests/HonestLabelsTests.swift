import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 버튼과 제목이 하는 일을 말한다(`2026-11-16-ios-qa13-polish` 11, 12, 13, 15).
/// 값은 화면 모델로, 화면 모양은 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct HonestLabelsTests {
    // MARK: - V17 책 추가 시트

    // MARK: - V20 되짚어 보기 버튼

    @Test(
        """
        REV-12 V20 사진 3장: 1·2번째 → "다음 사진", 3번째 → "마치기", 앞 사진에서 3개를 남겨도 같음 \
        (3번째에서 하나를 빼도 "마치기") / 사진 0장 → "마치기". 대조군: ReviewModel.swift에 "남기고" 0번
        """
    )
    func reviewButtonDropsCount() async throws {
        let marked = [ReviewFixtures.marked(1, 1), ReviewFixtures.marked(3, 4), ReviewFixtures.marked(6, 6)]
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: marked),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: marked),
            ReviewFixtures.photo("ph_3", shotOrder: 3, status: .ready, marked: marked),
        ]
        let harness = ReviewSelectHarness(reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)))
        let model = harness.model
        await model.onAppear()

        // 1번째: 3개를 남김
        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.keepCount == 3)
        #expect(model.nextButtonText == "다음 사진")

        // 2번째
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        try #require(model.selection(photoId: "ph_2")?.keepCount == 3)
        #expect(model.nextButtonText == "다음 사진")

        // 3번째(마지막)
        model.showNext()
        try #require(model.current?.photoId == "ph_3")
        try #require(model.selection(photoId: "ph_3")?.keepCount == 3)
        #expect(model.nextButtonText == "마치기")

        // 남길 개수가 바뀌어도 같은 문구
        model.toggle(ReviewRange(start: 6, end: 6))
        try #require(model.selection(photoId: "ph_3")?.keepCount == 2)
        #expect(model.nextButtonText == "마치기")

        // 사진 0장
        let empty = ReviewSelectHarness(reviewAPI: FakeReviewAPI(ReviewFixtures.fresh([], pollAfterMs: nil)))
        await empty.model.onAppear()
        try #require(empty.model.photos.isEmpty)
        #expect(empty.model.nextButtonText == "마치기")
    }
}
