import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08) 줄이 잔상 없이 0.4초로 움직이는지 본다(`2026-11-17-ios-review-motion` 단위 2).
/// 순수 함수(`ReviewJoin`, `ReviewCutTap`)와 모델은 값으로, 화면 꼴은 `ReviewView.swift` 소스(주석 줄 뺌)로 본다.
@MainActor
@Suite
struct ReviewRowMotionTests {
    // MARK: - 움직임 값

    @Test(
        "REV-02 V1 ReviewView에 Animation.smooth(duration: 0.4) 1번, .animation(Self.rowMotion, value: model.rows) 1번, .animation(Self.rowMotion, value: model.pageRows) 1번. 대조군: .animation(.smooth, value: model.rows) 0번, .animation(.smooth, value: model.isShowingOtherSentences) 1번"
    )
    func rowMotionIsSmoothPointFour() throws {
        let review = try Self.reviewSource()
        #expect(Self.count(of: "Animation.smooth(duration: 0.4)", in: review) == 1)
        #expect(Self.count(of: ".animation(Self.rowMotion, value: model.rows)", in: review) == 1)
        #expect(Self.count(of: ".animation(Self.rowMotion, value: model.pageRows)", in: review) == 1)

        // 대조군: 줄 움직임은 기본 .smooth가 아니고, 펼치기·접기는 그대로 .smooth다.
        #expect(Self.count(of: ".animation(.smooth, value: model.rows)", in: review) == 0)
        #expect(Self.count(of: ".animation(.smooth, value: model.isShowingOtherSentences)", in: review) == 1)
    }

    @Test(
        "REV-02 V2 ReviewView에 .easeOut(duration: 0.08) 1번, .easeOut(duration: 0.24).delay(0.12) 1번, .transition(Self.rowTransition) 2번(접힌 목록, 펼친 목록)"
    )
    func rowTransitionTimes() throws {
        let review = try Self.reviewSource()
        #expect(Self.count(of: ".easeOut(duration: 0.08)", in: review) == 1)
        #expect(Self.count(of: ".easeOut(duration: 0.24).delay(0.12)", in: review) == 1)
        #expect(Self.count(of: ".transition(Self.rowTransition)", in: review) == 2)
    }

    @Test(
        #"REV-02 V3 ReviewView에 ForEach(Array(rows.enumerated()), id: \.element.range.start) 2번, ForEach(Array(rows.enumerated()), id: \.element.id) 0번"#
    )
    func rowsKeyedByStart() throws {
        let review = try Self.reviewSource()
        #expect(Self.count(of: #"ForEach(Array(rows.enumerated()), id: \.element.range.start)"#, in: review) == 2)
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
        "REV-04 V5 ReviewView에 joinButton( 호출은 joinSlot 안 1번뿐, joinSlot( 호출 2번, .allowsHitTesting(shows) 1번, .accessibilityHidden(!shows) 1번. 대조군: if offset > 0, rows[offset - 1].isSelected 꼴 0번"
    )
    func joinSlotAlwaysThere() throws {
        let review = try Self.reviewSource()

        // 호출 수 = 이름이 나온 수 - 선언(`func 이름(`) 수.
        let joinButtonCalls =
            Self.count(of: "joinButton(", in: review) - Self.count(of: "func joinButton(", in: review)
        #expect(joinButtonCalls == 1)
        // joinSlot 안: `func joinSlot(` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지(함수 본문).
        let joinSlot = try #require(Self.firstBlock(after: "func joinSlot(", in: review), "joinSlot 본문을 찾지 못했다")
        #expect(Self.count(of: "joinButton(", in: joinSlot) == 1)

        let joinSlotCalls = Self.count(of: "joinSlot(", in: review) - Self.count(of: "func joinSlot(", in: review)
        #expect(joinSlotCalls == 2)
        #expect(Self.count(of: ".allowsHitTesting(shows)", in: review) == 1)
        #expect(Self.count(of: ".accessibilityHidden(!shows)", in: review) == 1)

        // 대조군: 이음 칸을 `if`로 넣고 빼는 꼴이 없다.
        #expect(Self.regexCount(of: #"if\s+offset\s*>\s*0\s*,\s*rows\[offset - 1\]\.isSelected"#, in: review) == 0)
    }

    @Test(
        "REV-04 V7 [3,5]를 4 뒤에서 나눔 → [3,4], [5,5] 둘 다 골라짐이고 ReviewJoin.shows true / 다시 잇기 → [3,5]"
    )
    func cutThenJoinShowsJoin() async throws {
        let (model, _) = try await loadedModel()
        model.tapSentence(idx: 5)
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

    // MARK: - 묶음 문장 사이 칸

    @Test(
        "REV-04 V6 ReviewView 묶음 줄에 \"나누기\" Text 1번, .scaleEffect(isSelected ? 1 : 0.6) 1번, .opacity(isSelected ? 1 : 0) 1번, .opacity(isSelected ? 1 : 0.5) 1번, .frame(height: isSelected ? 44 : DSSpacing.s2 * 2 + 1) 1번, Color.clear.frame(height: DSSpacing.s1) 0번. 대조군: 묶음 줄 본문(texts.enumerated() ForEach 안, .accessibilityActions 밖)에 if isSelected 0번"
    )
    func bundleGapAlwaysThere() throws {
        let review = try Self.reviewSource()
        let bundle = try Self.bundleRowSource(review)
        #expect(Self.count(of: "Text(\"나누기\")", in: bundle) == 1)
        #expect(Self.count(of: ".scaleEffect(isSelected ? 1 : 0.6)", in: bundle) == 1)
        #expect(Self.count(of: ".opacity(isSelected ? 1 : 0)", in: bundle) == 1)
        #expect(Self.count(of: ".opacity(isSelected ? 1 : 0.5)", in: bundle) == 1)
        #expect(Self.count(of: ".frame(height: isSelected ? 44 : DSSpacing.s2 * 2 + 1)", in: bundle) == 1)
        #expect(Self.count(of: "Color.clear.frame(height: DSSpacing.s1)", in: bundle) == 0)

        // 대조군: 문장 줄 본문에는 고름에 따라 조각을 넣고 빼는 분기가 없다.
        let body = try Self.bundleSentenceBody(bundle)
        #expect(Self.count(of: "if isSelected", in: body) == 0)
    }

    @Test(
        "REV-04 V17 ReviewCutTap.action(isSelected: true) → .cut / ReviewCutTap.action(isSelected: false) → .toggle. ReviewView에 ReviewCutTap.action( 1번이고 그 결과로 model.cut(range, after: 1번, onToggle() 1번을 부른다"
    )
    func cutTapDecidesAction() throws {
        #expect(ReviewCutTap.action(isSelected: true) == .cut)
        #expect(ReviewCutTap.action(isSelected: false) == .toggle)

        let review = try Self.reviewSource()
        #expect(Self.count(of: "ReviewCutTap.action(", in: review) == 1)
        // "그 결과로": `ReviewCutTap.action(`을 감싼 가장 안쪽 `{`…`}` 블록(버튼 동작 클로저나 그 값을 받는 함수 본문).
        // `switch`로 받든 `if … == .cut { } else { }`로 받든 두 갈래가 이 블록 안에 든다.
        let handler = try #require(
            Self.enclosingBlock(of: "ReviewCutTap.action(", in: review), "ReviewCutTap.action( 을 감싼 블록을 찾지 못했다")
        #expect(Self.count(of: "model.cut(range, after:", in: handler) == 1)
        #expect(Self.count(of: "onToggle()", in: handler) == 1)
    }

    @Test(
        "REV-02 V18 ReviewView 묶음 줄 본문에 checkMark( 1번이고 offset == 0 분기 안, Color.clear.frame(width: Self.checkColumnWidth 1번. 대조군: 한 문장 줄(rowLabel)에도 checkMark( 1번"
    )
    func bundleCheckOnFirstLineOnly() throws {
        let review = try Self.reviewSource()
        let body = try Self.bundleSentenceBody(try Self.bundleRowSource(review))
        #expect(Self.count(of: "checkMark(", in: body) == 1)
        // `offset == 0` 분기 안: 본문에서 `if offset == 0` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지.
        let firstLine = try #require(
            Self.firstBlock(after: "if offset == 0", in: body), "묶음 줄 본문에 offset == 0 분기가 없다")
        #expect(Self.count(of: "checkMark(", in: firstLine) == 1)
        #expect(Self.count(of: "Color.clear.frame(width: Self.checkColumnWidth", in: body) == 1)

        // 대조군: 한 문장 줄도 같은 체크를 쓴다. `func rowLabel(` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지.
        let rowLabel = try #require(Self.firstBlock(after: "func rowLabel(", in: review), "rowLabel 본문을 찾지 못했다")
        #expect(Self.count(of: "checkMark(", in: rowLabel) == 1)
    }

    // MARK: - 묶기 알림 띠, 체크

    @Test(
        "REV-02 V8 ReviewView에 .overlay(alignment: .bottom) 안에 mergeBanner( 1번, 그 밖의 mergeBanner( 호출 0번. 대조군: 이웃을 고르면 mergeNotice가 생기고 \"따로 두기\"에 사라짐"
    )
    func mergeBannerFloatsOverList() async throws {
        let review = try Self.reviewSource()
        // overlay 안: `.overlay(alignment: .bottom)` 바로 뒤(공백만 사이) 여는 `{`부터 짝 닫는 `}`까지(뒤따르는 클로저).
        let overlays = Self.trailingClosures(after: ".overlay(alignment: .bottom)", in: review)
        try #require(!overlays.isEmpty, ".overlay(alignment: .bottom) { … } 를 찾지 못했다")
        let inside = overlays.map { Self.count(of: "mergeBanner(", in: $0) }.reduce(0, +)
        #expect(inside == 1)
        let calls = Self.count(of: "mergeBanner(", in: review) - Self.count(of: "func mergeBanner(", in: review)
        #expect(calls - inside == 0)

        // 대조군: 띠는 모델에서 그대로 생기고 사라진다.
        let (model, _) = try await loadedModel()
        model.tapSentence(idx: 2)
        #expect(model.mergeNotice == MergeNotice(photoId: "ph_1", idx: 2))
        model.keepApart()
        #expect(model.mergeNotice == nil)
    }

    @Test(
        "IOS-32 V9 ReviewView에 matchedGeometryEffect 0번, @Namespace 0번, showsCheck 0번, SelectionCard 0번, showsBorder 0번, Image(systemName: off.symbol) 0번, DSCheckMark( 1번 이상"
    )
    func noGhostMakingShapes() throws {
        let review = try Self.reviewSource()
        #expect(Self.count(of: "matchedGeometryEffect", in: review) == 0)
        #expect(Self.count(of: "@Namespace", in: review) == 0)
        #expect(Self.count(of: "showsCheck", in: review) == 0)
        #expect(Self.count(of: "SelectionCard", in: review) == 0)
        #expect(Self.count(of: "showsBorder", in: review) == 0)
        #expect(Self.count(of: "Image(systemName: off.symbol)", in: review) == 0)
        #expect(Self.count(of: "DSCheckMark(", in: review) >= 1)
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

    /// 묶음 줄: `func bundleRow(` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지(함수 본문).
    private static func bundleRowSource(_ review: String) throws -> String {
        try #require(Self.firstBlock(after: "func bundleRow(", in: review), "bundleRow 본문을 찾지 못했다")
    }

    /// 묶음 줄 본문: 묶음 줄 안의 `ForEach(Array(texts.enumerated())` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지(문장마다 도는 클로저).
    /// 그 안에 `.accessibilityActions { … }`가 있으면 그 블록은 뺀다.
    private static func bundleSentenceBody(_ bundle: String) throws -> String {
        let body = try #require(
            Self.firstBlock(after: "ForEach(Array(texts.enumerated())", in: bundle),
            "묶음 줄에서 texts.enumerated() ForEach를 찾지 못했다")
        return Self.removingBlocks(after: ".accessibilityActions", in: body)
    }

    // MARK: - 괄호 블록

    private struct Block {
        let open: Int
        let close: Int
    }

    /// 짝 맞는 `{`…`}` 블록(여는 자리, 닫는 자리), 여는 자리 순. 문자열 리터럴과 `//`·`/* */` 주석 안의 괄호는 세지 않는다.
    private static func braceBlocks(in chars: [Character]) -> [Block] {
        var blocks: [Block] = []
        var stack: [Int] = []
        var inString = false
        var index = 0
        while index < chars.count {
            let char = chars[index]
            let next: Character? = index + 1 < chars.count ? chars[index + 1] : nil
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else if char == "/", next == "/" {
                while index < chars.count, chars[index] != "\n" { index += 1 }
                continue
            } else if char == "/", next == "*" {
                index += 2
                while index + 1 < chars.count, !(chars[index] == "*" && chars[index + 1] == "/") { index += 1 }
                index += 2
                continue
            } else if char == "\"" {
                inString = true
            } else if char == "{" {
                stack.append(index)
            } else if char == "}" {
                if let open = stack.popLast() { blocks.append(Block(open: open, close: index)) }
            }
            index += 1
        }
        return blocks.sorted { $0.open < $1.open }
    }

    /// `needle`이 나온 글자 자리들.
    private static func offsets(of needle: String, in chars: [Character]) -> [Int] {
        let target = Array(needle)
        guard !target.isEmpty, chars.count >= target.count else { return [] }
        return (0...(chars.count - target.count)).filter { start in
            chars[start..<(start + target.count)].elementsEqual(target)
        }
    }

    private static func inner(_ block: Block, _ chars: [Character]) -> String {
        String(chars[(block.open + 1)..<block.close])
    }

    /// 처음 나온 `marker` 뒤 처음 여는 `{`의 블록 안쪽(괄호 뺌).
    private static func firstBlock(after marker: String, in source: String) -> String? {
        let chars = Array(source)
        guard let start = offsets(of: marker, in: chars).first else { return nil }
        let end = start + marker.count
        guard let block = braceBlocks(in: chars).first(where: { $0.open >= end }) else { return nil }
        return inner(block, chars)
    }

    /// `marker`가 나올 때마다, 바로 뒤(공백만 사이)에 여는 `{`가 있으면 그 블록 안쪽.
    private static func trailingClosures(after marker: String, in source: String) -> [String] {
        let chars = Array(source)
        let blocks = braceBlocks(in: chars)
        return offsets(of: marker, in: chars).compactMap { start in
            var index = start + marker.count
            while index < chars.count, chars[index].isWhitespace { index += 1 }
            guard index < chars.count, chars[index] == "{" else { return nil }
            return blocks.first { $0.open == index }.map { inner($0, chars) }
        }
    }

    /// 처음 나온 `marker`를 감싼 가장 안쪽 블록 안쪽.
    private static func enclosingBlock(of marker: String, in source: String) -> String? {
        let chars = Array(source)
        guard let position = offsets(of: marker, in: chars).first else { return nil }
        let enclosing = braceBlocks(in: chars).filter { $0.open < position && position < $0.close }
        return enclosing.max { $0.open < $1.open }.map { inner($0, chars) }
    }

    /// `marker`부터 그 뒤 처음 여는 `{`의 짝 닫는 `}`까지를 모두 뺀다.
    private static func removingBlocks(after marker: String, in source: String) -> String {
        var chars = Array(source)
        while let start = offsets(of: marker, in: chars).first {
            let end = start + marker.count
            guard let block = braceBlocks(in: chars).first(where: { $0.open >= end }) else {
                chars.removeSubrange(start..<end)
                continue
            }
            chars.removeSubrange(start...block.close)
        }
        return String(chars)
    }
}
