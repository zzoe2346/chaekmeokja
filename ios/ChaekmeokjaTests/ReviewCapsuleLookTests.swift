import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기(S08)의 "묶기"·"나누기" 캡슐이 같은 모양인지 본다(`2026-11-17-ios-review-grouping` 단위 2).
/// 화면 꼴은 `ReviewView.swift` 소스(주석 줄 뺌)의 함수 본문으로, 접힌 목록의 나누기·묶기는 모델 값으로 본다.
@MainActor
@Suite
struct ReviewCapsuleLookTests {
    // MARK: - 문구

    @Test(
        #"REV-04 V4 앱 타깃 소스(주석 포함)에 "다시 잇기" 0번. ReviewView.swift에 Label("묶기", systemImage: "link") 1번"#
    )
    func joinLabelIsBundle() throws {
        let sources = try Self.appSources()
        try #require(!sources.isEmpty, "앱 타깃 .swift 파일을 찾지 못했다")
        let total = sources.reduce(0) { $0 + Self.count(of: "다시 잇기", in: $1.text) }
        #expect(total == 0, "다시 잇기가 남은 파일: \(sources.filter { $0.text.contains("다시 잇기") }.map(\.name))")

        let review = try Self.reviewSource()
        #expect(Self.count(of: #"Label("묶기", systemImage: "link")"#, in: review) == 1)
    }

    // MARK: - 캡슐 모양

    @Test(
        "REV-04 V5 ReviewView의 joinButton 본문에 .background(DSColor.surface, in: Capsule()) 1번, dashed 0번, .overlay(Capsule().stroke(DSColor.brand, lineWidth: 1)) 1번. 대조군: bundleRow 본문에도 .background(DSColor.surface, in: Capsule()) 1번"
    )
    func joinCapsuleMatchesCutCapsule() throws {
        let review = try Self.reviewSource()
        let join = try Self.joinButtonSource(review)
        #expect(Self.count(of: ".background(DSColor.surface, in: Capsule())", in: join) == 1)
        #expect(Self.count(of: "dashed", in: join) == 0)
        #expect(Self.count(of: ".overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))", in: join) == 1)

        // 대조군: 나누기 캡슐도 같은 바탕이다.
        let bundle = try Self.bundleRowSource(review)
        #expect(Self.count(of: ".background(DSColor.surface, in: Capsule())", in: bundle) == 1)
    }

    @Test(
        #"REV-04 V6 ReviewView의 bundleRow 본문에 Label("나누기", systemImage: "scissors") 1번, Text("나누기") 0번. 대조군: 같은 본문에 .scaleEffect(isSelected ? 1 : 0.6) 1번, dashed 1번 이상"#
    )
    func cutCapsuleHasScissors() throws {
        let review = try Self.reviewSource()
        let bundle = try Self.bundleRowSource(review)
        #expect(Self.count(of: #"Label("나누기", systemImage: "scissors")"#, in: bundle) == 1)
        #expect(Self.count(of: #"Text("나누기")"#, in: bundle) == 0)

        // 대조군: 나누기 움직임과 점선은 그대로다.
        #expect(Self.count(of: ".scaleEffect(isSelected ? 1 : 0.6)", in: bundle) == 1)
        #expect(Self.count(of: "dashed", in: bundle) >= 1)
    }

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

    // MARK: - 소스 읽기

    private struct SourceFile {
        let name: String
        let text: String
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/Chaekmeokja` 아래 모든 `.swift` 파일, 주석 그대로.
    private static func appSources() throws -> [SourceFile] {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return try enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .map { SourceFile(name: $0.lastPathComponent, text: try String(contentsOf: $0, encoding: .utf8)) }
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

    /// 묶기 캡슐: `func joinButton(` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지(함수 본문).
    private static func joinButtonSource(_ review: String) throws -> String {
        try #require(Self.firstBlock(after: "func joinButton(", in: review), "joinButton 본문을 찾지 못했다")
    }

    /// 묶음 줄: `func bundleRow(` 뒤 처음 여는 `{`부터 짝 닫는 `}`까지(함수 본문).
    private static func bundleRowSource(_ review: String) throws -> String {
        try #require(Self.firstBlock(after: "func bundleRow(", in: review), "bundleRow 본문을 찾지 못했다")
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

    /// 처음 나온 `marker` 뒤 처음 여는 `{`의 블록 안쪽(괄호 뺌).
    private static func firstBlock(after marker: String, in source: String) -> String? {
        let chars = Array(source)
        guard let start = offsets(of: marker, in: chars).first else { return nil }
        let end = start + marker.count
        guard let block = braceBlocks(in: chars).first(where: { $0.open >= end }) else { return nil }
        return String(chars[(block.open + 1)..<block.close])
    }
}
