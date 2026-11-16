import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 묶음 보이기, 가위로 나누기, 다시 잇기, 이웃 묶기 알림(QA6-01, QA6-02).
@MainActor
@Suite
struct ReviewBundleTests {
    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    private func loadedModel() async throws -> (ReviewModel, ReviewSelectHarness) {
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
        ]
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences())))
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        await model.showOtherSentences()
        return (model, harness)
    }

    @Test("QA6-01 펼친 목록: 고른 [3,4]는 한 줄, 나머지는 한 문장씩. 줄 수 8, 고른 줄 1 = 버튼 1개")
    func pageRowsGroupSelectedRange() async throws {
        let (model, _) = try await loadedModel()

        let rows = model.pageRows
        #expect(
            rows.map(\.range) == [1, 2].map { Self.range($0, $0) } + [Self.range(3, 4)]
                + (5...9).map { Self.range($0, $0) })
        #expect(rows.filter(\.isSelected).map(\.range) == [Self.range(3, 4)])
        #expect(rows.first { $0.range == Self.range(3, 4) }?.sentences.map(\.idx) == [3, 4])
        #expect(model.nextButtonText == "1개 남기고 다음 사진" || model.nextButtonText == "다음 사진")
    }

    @Test("QA6-02 가위: [3,5]를 4 뒤에서 나눔 → [3,4], [5,5] 둘 다 고름. 다시 잇기 → [3,5]. 대조군: 붙지 않은 두 범위는 안 이음")
    func cutAndJoin() async throws {
        let (model, _) = try await loadedModel()
        model.tapSentence(idx: 5)
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])

        model.cut(Self.range(3, 5), after: 4)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(5, 5)])
        #expect(model.nextButtonText == "2개 남기고 다음 사진" || model.nextButtonText == "다음 사진")

        model.join(Self.range(3, 4), Self.range(5, 5))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])

        model.tapSentence(idx: 8)
        model.join(Self.range(3, 5), Self.range(8, 8))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5), Self.range(8, 8)])
    }

    @Test("QA6-02 이웃을 고르면 띠가 사진마다 한 번 뜸. 따로 두기 → 고른 문장만 떨어져 고른 채로. 대조군: 붙지 않으면 띠 없음")
    func mergeNoticeAndKeepApart() async throws {
        let (model, _) = try await loadedModel()

        model.tapSentence(idx: 8)
        #expect(model.mergeNotice == nil)

        model.tapSentence(idx: 2)
        #expect(model.mergeNotice == MergeNotice(photoId: "ph_1", idx: 2))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 4), Self.range(8, 8)])

        model.keepApart()
        #expect(model.mergeNotice == nil)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 2), Self.range(3, 4), Self.range(8, 8)])

        // 같은 사진에서는 다시 뜨지 않는다.
        model.tapSentence(idx: 5)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 2), Self.range(3, 5), Self.range(8, 8)])
        #expect(model.mergeNotice == nil)
    }

    @Test("QA6-02 따로 두기: 묶음 가운데 문장이면 양쪽에서 떼어 [2,2], [3,3], [4,4]")
    func keepApartMiddle() async throws {
        let (model, _) = try await loadedModel()
        model.tapSentence(idx: 4)  // [3,4] 해제
        model.tapSentence(idx: 2)
        model.tapSentence(idx: 4)
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 2), Self.range(4, 4)])

        model.tapSentence(idx: 3)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 4)])
        #expect(model.mergeNotice?.idx == 3)

        model.keepApart()
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(2, 2), Self.range(3, 3), Self.range(4, 4)])
    }
}

/// 다시 들어왔을 때 저장된 고르기의 글(QA7).
@MainActor
@Suite
struct ReviewReentryTests {
    @Test("QA7-01 저장된 고르기 {[1,1], [3,4]}로 다시 들어옴 → [1,1] 줄 글이 비어 문장을 받아야 함. 받은 뒤 \"문장 1\". 대조군: 표시 묶음만 저장 → 받지 않아도 됨")
    func reentryLoadsOtherSentenceText() async throws {
        let draft = ReviewDraft(
            selections: [ReviewRange(start: 1, end: 1), ReviewRange(start: 3, end: 4)], manualTexts: [], skipped: false,
            updatedAt: Date(timeIntervalSince1970: 0))
        let photos = [
            ReviewFixtures.photo(
                "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)], draft: draft),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
        ]
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences())))
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")

        #expect(model.needsSentenceTexts == true)
        #expect(model.rows.first?.text == "")
        await model.loadSentences()
        #expect(model.needsSentenceTexts == false)
        #expect(model.rows.map(\.text).first == "문장 1")

        model.showNext()
        #expect(model.needsSentenceTexts == false)
    }

    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    private func reentered(_ draft: [ReviewRange]) async throws -> ReviewModel {
        let photos = [
            ReviewFixtures.photo(
                "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(3, 4)],
                draft: ReviewDraft(
                    selections: draft, manualTexts: [], skipped: false, updatedAt: Date(timeIntervalSince1970: 0))),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
        ]
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences())))
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        await model.loadSentences()
        return model
    }

    @Test("QA7-02 다시 들어와 고른 다른 문장 [1,1]을 끄면 줄은 남고 체크만 빠짐. 대조군: 표시 묶음 [3,4]는 그대로 고른 채")
    func uncheckRestoredOtherKeepsRow() async throws {
        let model = try await reentered([Self.range(1, 1), Self.range(3, 4)])

        model.toggle(Self.range(1, 1))
        #expect(model.rows.map(\.range) == [Self.range(1, 1), Self.range(3, 4)])
        #expect(model.rows.map(\.isSelected) == [false, true])
        #expect(model.rows.first?.text == "문장 1")
    }

    @Test("QA7-02 표시 [3,4]를 나눠 [3,3]만 남기고 다시 들어옴 → 4가 안 고른 줄로 보임. 대조군: 다 고르면 남은 줄 없음")
    func partialMarkedShowsRest() async throws {
        let model = try await reentered([Self.range(3, 3)])
        #expect(model.rows.map(\.range) == [Self.range(3, 3), Self.range(4, 4)])
        #expect(model.rows.map(\.isSelected) == [true, false])
        #expect(model.rows.map(\.text) == ["문장 3", "문장 4"])

        let whole = try await reentered([Self.range(3, 3), Self.range(4, 4)])
        #expect(whole.rows.map(\.isSelected) == [true, true])
    }

    @Test("QA7-03 펼친 목록: 앞 문장 2를 골라 [2,4]가 되어도 \"표시한 문장\" 태그 유지. 대조군: 표시 없는 [8,8]은 태그 없음")
    func bundleKeepsMarkedTag() async throws {
        let model = try await reentered([Self.range(3, 4)])
        await model.showOtherSentences()
        model.tapSentence(idx: 2)
        model.tapSentence(idx: 8)
        let rows = model.pageRows
        #expect(rows.first { $0.range == Self.range(2, 4) }?.tag == "표시한 문장")
        #expect(rows.first { $0.range == Self.range(8, 8) }?.tag == nil)
    }
}
