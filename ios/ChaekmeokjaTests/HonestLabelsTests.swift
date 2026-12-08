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

        // 대조군: 숫자를 붙이는 문구가 없다.
        let source = try Self.sourceWithoutComments(at: Self.reviewModel)
        #expect(Self.count(of: "남기고", in: source) == 0)
    }

    // MARK: - 소스 읽기

    private static let bookDetailView = "Chaekmeokja/Features/BookDetail/BookDetailView.swift"
    private static let bookDetailModel = "Chaekmeokja/Features/BookDetail/BookDetailModel.swift"
    private static let bookAddView = "Chaekmeokja/Features/Library/BookAddView.swift"
    private static let reviewModel = "Chaekmeokja/Features/Review/ReviewModel.swift"

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        try withoutCommentLines(String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8))
    }

    private static func withoutCommentLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `Chaekmeokja/` 아래 모든 `.swift`를 주석 줄을 빼고 이어 붙인 것.
    private static func appSourcesWithoutComments() throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        try #require(!files.isEmpty)
        return try files.map { try withoutCommentLines(String(contentsOf: $0, encoding: .utf8)) }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 낱말 하나라도 담은 줄(앞뒤 공백 뺌).
    private static func lines(containing needles: [String], in text: String) -> [String] {
        text.components(separatedBy: "\n")
            .filter { line in needles.contains { line.contains($0) } }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: 식 찾기

    /// `name(`으로 시작하는 호출 식마다 그 식 끝까지(괄호, 뒤 클로저, `라벨:` 클로저, `.수식어(…)` 사슬).
    /// 사슬은 들여쓰기와 줄바꿈에 기대지 않고 글자로 이어 읽는다.
    private static func calls(named name: String, in source: String) -> [String] {
        var result: [String] = []
        var searchStart = source.startIndex
        while let found = source.range(of: "\(name)(", range: searchStart..<source.endIndex) {
            let before = found.lowerBound == source.startIndex ? nil : source[source.index(before: found.lowerBound)]
            if let before, before.isLetter || before.isNumber || before == "_" {
                searchStart = found.upperBound
                continue
            }
            result.append(viewExpression(from: found.lowerBound, in: source))
            searchStart = found.upperBound
        }
        return result
    }

    private static func viewExpression(from start: String.Index, in source: String) -> String {
        let chars = Array(source[start...])
        var index = identifierEnd(chars, from: 0)
        while true {
            var next = index
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count else { break }
            let char = chars[next]
            if char == "(" || char == "{" {
                // 줄을 바꾼 뒤의 `(`, `{`는 다음 문장이라 넣지 않는다.
                if char == "(", chars[index..<next].contains(where: \.isNewline) { break }
                index = closingIndex(chars, from: next) + 1
            } else if char == "." {
                let end = identifierEnd(chars, from: next + 1)
                guard end > next + 1 else { break }
                index = end
            } else if char.isLetter {
                // `label:`, `actions:` 같은 뒤 클로저 라벨
                var end = identifierEnd(chars, from: next)
                guard end < chars.count, chars[end] == ":" else { break }
                end += 1
                var brace = end
                while brace < chars.count, chars[brace].isWhitespace { brace += 1 }
                guard brace < chars.count, chars[brace] == "{" else { break }
                index = end
            } else {
                break
            }
        }
        return String(chars[0..<min(index, chars.count)])
    }

    private static func identifierEnd(_ chars: [Character], from start: Int) -> Int {
        var index = start
        while index < chars.count, chars[index].isLetter || chars[index].isNumber || chars[index] == "_" {
            index += 1
        }
        return index
    }

    /// `start`의 여는 괄호와 짝인 닫는 괄호 자리. 문자열 안의 괄호는 세지 않는다. 짝이 없으면 끝.
    private static func closingIndex(_ chars: [Character], from start: Int) -> Int {
        var depth = 0
        var inString = false
        var index = start
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "(", "{", "[": depth += 1
                case ")", "}", "]":
                    depth -= 1
                    if depth == 0 { return index }
                default: break
                }
            }
            index += 1
        }
        return chars.count - 1
    }

    // MARK: 감싼 줄 찾기

    /// 그 줄을 감싼 줄들(안쪽부터, 앞뒤 공백 뺌). 위로 올라가며 들여쓰기가 더 얕은 첫 줄을 차례로 모은다.
    private static func enclosingHeads(ofLineAt lineIndex: Int, in lines: [String]) -> [String] {
        var heads: [String] = []
        var indent = indentation(of: lines[lineIndex])
        var index = lineIndex - 1
        while index >= 0, indent > 0 {
            let line = lines[index]
            index -= 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let lineIndent = indentation(of: line)
            if lineIndent < indent {
                heads.append(trimmed)
                indent = lineIndent
            }
        }
        return heads
    }

    private static func enclosingHeads(ofFirstLineContaining needle: String, in source: String) -> [String] {
        let lines = source.components(separatedBy: "\n")
        guard let found = lines.firstIndex(where: { $0.contains(needle) }) else { return [] }
        return enclosingHeads(ofLineAt: found, in: lines)
    }

    private static func enclosingHeadsOfEveryLine(containing needle: String, in source: String) -> [[String]] {
        let lines = source.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].contains(needle) }.map { enclosingHeads(ofLineAt: $0, in: lines) }
    }

    /// 상태로 가르는 줄(`if`, `else`, `case`, `switch`, `guard`).
    private static func isBranchHead(_ head: String) -> Bool {
        ["if ", "} else", "else ", "case ", "switch ", "guard "].contains { head.hasPrefix($0) }
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }
}
