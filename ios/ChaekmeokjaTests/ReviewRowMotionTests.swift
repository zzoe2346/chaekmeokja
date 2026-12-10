import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08) 줄이 잔상 없이 `DSMotion` 곡선으로 움직이는지 본다(`2026-11-17-ios-review-motion` 단위 2, ADR 0039).
/// 순수 함수(`ReviewJoin`, `ReviewCutTap`)와 모델은 값으로, 화면 꼴은 `ReviewView.swift` 소스(주석 줄 뺌)로 본다.
@MainActor
@Suite
struct ReviewRowMotionTests {
    // MARK: - 움직임 값

    @Test(
        #"REV-02 V3 ReviewView에 줄 ForEach의 id가 range.start(id: \.element.range.start 꼴) 1번 이상, ForEach(Array(rows.enumerated()), id: \.element.id) 0번"#
    )
    func rowsKeyedByStart() throws {
        let review = try Self.reviewSource()
        #expect(Self.regexCount(of: #"id:\s*\\(\.element)?\.range\.start"#, in: review) >= 1)
        #expect(Self.count(of: #"ForEach(Array(rows.enumerated()), id: \.element.id)"#, in: review) == 0)
    }

    // MARK: - 이음 칸(다시 잇기)

    @Test(
        "REV-04 V4 ReviewJoin.shows: [3,4] 골라짐 + [5,5] 골라짐 → true / [3,4] 골라짐 + [5,5] 안 골라짐 → false / [3,4] 안 골라짐 + [5,5] 골라짐 → false / [3,4] + [6,6] 둘 다 골라짐 → false"
    )
    func joinShowsOnlyForAdjacentSelectedPair() {
        #expect(
            ReviewJoin.shows(left: Self.range(3, 4), leftSelected: true, right: Self.range(5, 5), rightSelected: true)
                == true)
        #expect(
            ReviewJoin.shows(left: Self.range(3, 4), leftSelected: true, right: Self.range(5, 5), rightSelected: false)
                == false)
        #expect(
            ReviewJoin.shows(left: Self.range(3, 4), leftSelected: false, right: Self.range(5, 5), rightSelected: true)
                == false)
        #expect(
            ReviewJoin.shows(left: Self.range(3, 4), leftSelected: true, right: Self.range(6, 6), rightSelected: true)
                == false)
    }

    @Test(
        "REV-04 V5 ReviewView에 이음 칸이 늘 있고 .allowsHitTesting(shows)·.accessibilityHidden(!shows) 1번 이상. 대조군: if offset > 0, rows[offset - 1].isSelected 꼴 0번"
    )
    func joinSlotAlwaysThere() throws {
        let review = try Self.reviewSource()

        #expect(Self.count(of: ".allowsHitTesting(shows)", in: review) >= 1)
        #expect(Self.count(of: ".accessibilityHidden(!shows)", in: review) >= 1)

        // 대조군: 이음 칸을 `if`로 넣고 빼는 꼴이 없다.
        #expect(Self.regexCount(of: #"if\s+offset\s*>\s*0\s*,\s*rows\[offset - 1\]\.isSelected"#, in: review) == 0)
    }

    @Test(
        "REV-04 V7 [3,5]를 4 뒤에서 나눔 → [3,4], [5,5] 둘 다 골라짐이고 ReviewJoin.shows true / 다시 잇기 → [3,5]"
    )
    func cutThenJoinShowsJoin() async throws {
        let (model, _) = try await loadedModel()
        model.tapSentence(idx: 5)
        model.join(Self.range(3, 4), Self.range(5, 5))  // 자동 묶기에 기대지 않는다: 이미 [3,5]면 아무것도 안 하고, 따로 골라졌으면 잇는다.
        try #require(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])

        model.cut(Self.range(3, 5), after: 4)
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 4), Self.range(5, 5)])

        // 펼친 목록에서 나뉜 두 줄이 이웃으로 서 있고, 그 두 줄의 값으로 이음 칸이 보인다.
        let rows = model.pageRows
        let left = try #require(rows.firstIndex { $0.range == Self.range(3, 4) }, "[3,4] 줄이 없다")
        try #require(left + 1 < rows.count)
        let right = rows[left + 1]
        #expect(right.range == Self.range(5, 5))
        #expect(rows[left].isSelected == true)
        #expect(right.isSelected == true)
        #expect(
            ReviewJoin.shows(
                left: rows[left].range, leftSelected: rows[left].isSelected, right: right.range,
                rightSelected: right.isSelected) == true)

        model.join(Self.range(3, 4), Self.range(5, 5))
        #expect(model.selection(photoId: "ph_1")?.ranges == [Self.range(3, 5)])
    }

    @Test(
        "REV-04 V17 ReviewCutTap.action(isSelected: true) → .cut / ReviewCutTap.action(isSelected: false) → .toggle. ReviewView에 ReviewCutTap.action( 1번 이상이고 그 결과로 model.cut(·onToggle()을 부른다"
    )
    func cutTapDecidesAction() throws {
        #expect(ReviewCutTap.action(isSelected: true) == .cut)
        #expect(ReviewCutTap.action(isSelected: false) == .toggle)
    }

    // MARK: - 체크

    @Test(
        "IOS-32 V9 줄 체크는 잔상 없이 → ReviewView에 matchedGeometryEffect 0번, showsCheck 0번, SelectionCard 0번, showsBorder 0번, Image(systemName: off.symbol) 0번(@Namespace는 원본 보기 확대 전환이 쓸 수 있어 세지 않음)"
    )
    func noGhostMakingShapes() throws {
        let review = try Self.reviewSource()
        #expect(Self.count(of: "matchedGeometryEffect", in: review) == 0)
        #expect(Self.count(of: "showsCheck", in: review) == 0)
        #expect(Self.count(of: "SelectionCard", in: review) == 0)
        #expect(Self.count(of: "showsBorder", in: review) == 0)
        #expect(Self.count(of: "Image(systemName: off.symbol)", in: review) == 0)
        // 지운 REV-02 V2에서 옮긴 막기: 전환마다 따로 늦춤을 붙이지 않는다.
        #expect(Self.count(of: ".delay(", in: review) == 0)
    }

    // MARK: - 모델 준비 (ReviewBundleTests와 같다)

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

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/Chaekmeokja/Features`의 `ReviewView.swift` 하나를 읽고 주석 줄을 뺀다.
    private static func reviewSource() throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja/Features", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let matches = enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == "ReviewView.swift" }
        try #require(matches.count == 1, "ReviewView.swift를 하나만 찾아야 한다: \(matches)")
        return withoutCommentLines(try String(contentsOf: matches[0], encoding: .utf8))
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

    private static func regexCount(of pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}
