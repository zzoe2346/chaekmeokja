import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 펼친 목록에서 누른 문장만 골라짐(REV-14). 저절로 묶이지 않고 "묶기"로만 잇는다.
@MainActor
@Suite
struct ReviewTapSingleTests {
    // MARK: - V1

    @Test(
        "REV-14 V1 펼친 목록 {[3,4]}에서 5를 누름 → {[3,4], [5,5]} / 2를 누름 → {[2,2], [3,4]} / {[3,4], [6,7]}에서 5를 누름 → {[3,4], [5,5], [6,7]}. 대조군: {[3,4]}에서 4를 누름 → {} / 9를 누름 → {[3,4], [9,9]}"
    )
    func tapNeighborSelectsOnlyThatSentence() async throws {
        let right = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        right.tapSentence(idx: 5)
        #expect(right.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(5, 5)])

        let left = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        left.tapSentence(idx: 2)
        #expect(left.selection(photoId: "ph_1")?.ranges == [Self.range(2, 2), Self.range(3, 4)])

        let between = try await expanded(
            marked: [ReviewFixtures.marked(3, 4), ReviewFixtures.marked(6, 7)], sentenceMarks: [3, 4, 6, 7])
        between.tapSentence(idx: 5)
        #expect(
            between.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(5, 5), Self.range(6, 7)])

        // 대조군: 든 범위의 문장을 누르면 그 범위가 빠지고, 떨어진 문장은 따로 들어간다.
        let inside = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        inside.tapSentence(idx: 4)
        #expect(inside.selection(photoId: "ph_1")?.ranges == [])

        let apart = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        apart.tapSentence(idx: 9)
        #expect(apart.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(9, 9)])
    }

    // MARK: - V2

    @Test(
        "REV-14 V2 펼친 목록 {[3,4]}에서 5를 누름 → pageRows에 [3,4]와 [5,5]가 이웃으로 둘 다 골라짐, ReviewJoin.shows true / join([3,4], [5,5]) → {[3,5]}, pageRows에 [3,5] 한 줄. 대조군: {[3,4]}에서 9를 누름 → [3,4]와 [9,9] 사이 ReviewJoin.shows false"
    )
    func neighborShowsJoinAndJoins() async throws {
        let model = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        model.tapSentence(idx: 5)

        let rows = model.pageRows
        let leftIndex = try #require(rows.firstIndex { $0.range == Self.range(3, 4) }, "pageRows에 [3,4] 줄이 없다")
        let rightIndex = try #require(rows.firstIndex { $0.range == Self.range(5, 5) }, "pageRows에 [5,5] 줄이 없다")
        #expect(rightIndex == leftIndex + 1)
        let left = rows[leftIndex]
        let right = rows[rightIndex]
        #expect(left.isSelected == true)
        #expect(right.isSelected == true)
        #expect(
            ReviewJoin.shows(
                left: left.range, leftSelected: left.isSelected, right: right.range, rightSelected: right.isSelected)
                == true)

        model.join(Self.range(3, 4), Self.range(5, 5))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])
        let joined = model.pageRows
        #expect(joined.filter { $0.range == Self.range(3, 5) }.count == 1)
        #expect(joined.contains { $0.range == Self.range(3, 4) } == false)
        #expect(joined.contains { $0.range == Self.range(5, 5) } == false)

        // 대조군: 떨어진 두 고른 범위 사이에는 묶기가 없다.
        let control = try await expanded(marked: [ReviewFixtures.marked(3, 4)])
        control.tapSentence(idx: 9)
        let controlRows = control.pageRows
        let marked = try #require(controlRows.first { $0.range == Self.range(3, 4) }, "pageRows에 [3,4] 줄이 없다")
        let far = try #require(controlRows.first { $0.range == Self.range(9, 9) }, "pageRows에 [9,9] 줄이 없다")
        #expect(marked.isSelected == true)
        #expect(far.isSelected == true)
        #expect(
            ReviewJoin.shows(
                left: marked.range, leftSelected: marked.isSelected, right: far.range, rightSelected: far.isSelected)
                == false)
    }

    // MARK: - V3

    @Test(
        "REV-14 V3 앱 타깃 소스(주석 포함)에 MergeNotice·mergeNotice·keepApart·dismissMergeNotice·notifiedMergePhotos·mergeBanner·\"옆 문장과 묶었어요\"·\"따로 두기\" 0번. 대조군: ReviewView.swift에 model.join( 1번 이상"
    )
    func mergeNoticeIsGone() throws {
        let files = try Self.appSwiftFiles()
        try #require(files.isEmpty == false, "앱 타깃 .swift 파일을 찾지 못했다")
        let all = try files.map { try String(contentsOf: $0, encoding: .utf8) }.joined(separator: "\n")

        #expect(Self.count(of: "MergeNotice", in: all) == 0)
        #expect(Self.count(of: "mergeNotice", in: all) == 0)
        #expect(Self.count(of: "keepApart", in: all) == 0)
        #expect(Self.count(of: "dismissMergeNotice", in: all) == 0)
        #expect(Self.count(of: "notifiedMergePhotos", in: all) == 0)
        #expect(Self.count(of: "mergeBanner", in: all) == 0)
        #expect(Self.count(of: "옆 문장과 묶었어요", in: all) == 0)
        #expect(Self.count(of: "따로 두기", in: all) == 0)

        // 대조군: 묶기 버튼이 부르는 잇기는 남아 있다. 주석 줄은 세지 않는다.
        let reviews = files.filter { $0.lastPathComponent == "ReviewView.swift" }
        try #require(reviews.count == 1, "ReviewView.swift를 하나만 찾아야 한다: \(reviews)")
        let review = Self.withoutCommentLines(try String(contentsOf: reviews[0], encoding: .utf8))
        #expect(Self.count(of: "model.join(", in: review) >= 1)
    }

    // MARK: - V8

    @Test(
        "REV-14 V8 다시 들어온 사진({[3,4]} 저장)의 펼친 목록에서 2를 누르고 join([2,2], [3,4]) → [2,4] 줄 태그 \"표시한 문장\". 대조군: 표시 없는 8을 누름 → [8,8] 줄 태그 nil"
    )
    func joinedBundleKeepsMarkedTag() async throws {
        let model = try await reentered([Self.range(3, 4)])
        await model.showOtherSentences()

        model.tapSentence(idx: 2)
        model.join(Self.range(2, 2), Self.range(3, 4))
        model.tapSentence(idx: 8)

        let rows = model.pageRows
        let bundle = try #require(rows.first { $0.range == Self.range(2, 4) }, "pageRows에 [2,4] 줄이 없다")
        #expect(bundle.tag == "표시한 문장")
        let other = try #require(rows.first { $0.range == Self.range(8, 8) }, "pageRows에 [8,8] 줄이 없다")
        #expect(other.tag == nil)
    }

    // MARK: - 모델 준비

    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewRange(start: start, end: end)
    }

    /// 표시 `marked`인 사진 ph_1을 열고 "다른 문장 더 보기"를 펼친 모델. 처음 고른 범위는 표시 범위다.
    private func expanded(marked: [ReviewMarked], sentenceMarks: Set<Int> = [3, 4]) async throws -> ReviewModel {
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: marked),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: [ReviewFixtures.marked(3, 4)]),
        ]
        let harness = ReviewSelectHarness(
            reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences(marked: sentenceMarks))))
        let model = harness.model
        await model.onAppear()
        try #require(model.current?.photoId == "ph_1")
        await model.showOtherSentences()
        try #require(model.selection(photoId: "ph_1")?.ranges == marked.map { Self.range($0.start, $0.end) })
        return model
    }

    /// 표시 [3,4]이고 `draft`를 저장해 둔 사진 ph_1로 다시 들어와 문장 글을 받은 모델.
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
        _ = await model.loadSentences()
        return model
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// 앱 타깃 `ios/Chaekmeokja` 아래 모든 `.swift` 파일.
    private static func appSwiftFiles() throws -> [URL] {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
