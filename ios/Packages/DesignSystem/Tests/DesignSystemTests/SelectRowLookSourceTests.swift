import Foundation
import Testing

/// 되짚어 보기 묶음 행이 `SelectRow`로 옮겨 와도 머지된 REV-04 V5·V6, REV-02 V18, IOS-32 V9, SEO-161 V46,
/// SEO-160 V10이 `ReviewView.swift`에서 지키던 모양을 그대로 갖는지 `SelectRow.swift` 소스(주석 뺌)로 본다(SEO-172).
@Suite
struct SelectRowLookSourceTests {
    @Test(
        "SEO-172 V9 (REV-04 V6) SelectRow 소스에 scaleEffect 1 : 0.6, opacity 1 : 0, opacity 1 : 0.5가 1번씩, 높이 44 또는 tapMin 아니면 DSSpacing.s2 * 2 + 1인 frame 1번, Color.clear.frame(height: DSSpacing.s1) 0번"
    )
    func bundleGapAlwaysThere() throws {
        let row = try Self.selectRowSource()
        #expect(Self.count(of: ".scaleEffect(isSelected ? 1 : 0.6)", in: row) == 1)
        #expect(Self.count(of: ".opacity(isSelected ? 1 : 0)", in: row) == 1)
        #expect(Self.count(of: ".opacity(isSelected ? 1 : 0.5)", in: row) == 1)
        #expect(
            Self.regexCount(
                of: #"\.frame\(height: isSelected \? (44|DSSpacing\.tapMin) : DSSpacing\.s2 \* 2 \+ 1\)"#, in: row) == 1
        )
        #expect(Self.count(of: "Color.clear.frame(height: DSSpacing.s1)", in: row) == 0)
    }

    @Test(
        "SEO-172 V10 (REV-02 V18, IOS-32 V9) SelectRow 소스에 DSCheckMark( 1번 이상이고 문장마다 도는 본문의 첫 줄 분기(이름 == 0) 안에 DSCheckMark( 1번, 같은 본문에 Color.clear.frame(width: 1번 이상, 그 본문(접근성 동작 블록 밖)에 if isSelected 0번"
    )
    func checkOnFirstLineOnly() throws {
        let row = try Self.selectRowSource()
        #expect(Self.count(of: "DSCheckMark(", in: row) >= 1)

        let chars = Array(row)
        let blocks = Self.braceBlocks(in: chars)
        // 첫 줄 분기(`if 이름 == 0`) 가운데 바로 뒤 블록에 체크가 든 것.
        let branches = Self.regexOffsets(of: #"if\s+[A-Za-z_][A-Za-z0-9_]*\s*==\s*0\b"#, in: row)
        let branch = try #require(
            branches.first { offset in
                blocks.first { $0.open > offset }.map { Self.inner($0, chars).contains("DSCheckMark(") } ?? false
            },
            "첫 줄 분기(if 이름 == 0) 안에 DSCheckMark( 가 없다")
        let firstLine = try #require(blocks.first { $0.open > branch }, "첫 줄 분기 블록을 찾지 못했다")
        #expect(Self.count(of: "DSCheckMark(", in: Self.inner(firstLine, chars)) == 1)

        // 첫 줄 분기를 감싼 가장 안쪽 블록 = 문장마다 도는 본문.
        let body = try #require(
            blocks.filter { $0.open < branch && branch < $0.close }.max { $0.open < $1.open },
            "첫 줄 분기를 감싼 본문을 찾지 못했다")
        let sentenceBody = Self.removingBlocks(after: ".accessibilityActions", in: Self.inner(body, chars))
        #expect(Self.count(of: "Color.clear.frame(width:", in: sentenceBody) >= 1)
        #expect(Self.count(of: "if isSelected", in: sentenceBody) == 0)
    }

    @Test(
        "SEO-172 V11 (SEO-161 V46, REV-04 V5, SEO-160 V10) SelectRow 소스에 scissors Label 1번, 캡슐 바탕 DSColor.surface 1번, 캡슐 테두리 DSStroke.hairline 1번, 점선 StrokeStyle hairline 1번 이상"
    )
    func cutCapsuleLook() throws {
        let row = try Self.selectRowSource()
        #expect(Self.regexCount(of: #"Label\([^\n]*systemImage: "scissors"\)"#, in: row) == 1)
        #expect(Self.count(of: ".background(DSColor.surface, in: Capsule())", in: row) == 1)
        #expect(Self.count(of: "Capsule().stroke(DSColor.brand, lineWidth: DSStroke.hairline)", in: row) == 1)
        #expect(Self.count(of: "StrokeStyle(lineWidth: DSStroke.hairline, dash:", in: row) >= 1)
    }

    @Test(
        "SEO-172 V12 소스 도우미 대조군 → 첫 줄 분기 표본에서 분기 안 DSCheckMark( 1번, 접근성 동작 블록 속 if isSelected는 빼고 셈, 주석 줄 속 scaleEffect는 세지 않음"
    )
    func helperControls() throws {
        let sample = """
            ForEach(Array(texts.enumerated()), id: \\.offset) { offset, text in
                if offset == 0 {
                    DSCheckMark(isOn: isSelected)
                } else {
                    Color.clear.frame(width: 22, height: 1)
                }
                Text(text).accessibilityActions {
                    if isSelected { Button("a") {} }
                }
            }
            """
        let chars = Array(sample)
        let branch = try #require(Self.regexOffsets(of: #"if\s+[A-Za-z_][A-Za-z0-9_]*\s*==\s*0\b"#, in: sample).first)
        let blocks = Self.braceBlocks(in: chars)
        let firstLine = try #require(blocks.first { $0.open > branch })
        #expect(Self.count(of: "DSCheckMark(", in: Self.inner(firstLine, chars)) == 1)
        let body = try #require(blocks.filter { $0.open < branch && branch < $0.close }.max { $0.open < $1.open })
        let inner = Self.inner(body, chars)
        #expect(Self.count(of: "if isSelected", in: inner) == 1)
        #expect(
            Self.count(of: "if isSelected", in: Self.removingBlocks(after: ".accessibilityActions", in: inner)) == 0)

        let commented = Self.withoutCommentLines("    // .scaleEffect(isSelected ? 1 : 0.6)\nlet a = 1")
        #expect(Self.count(of: ".scaleEffect(isSelected ? 1 : 0.6)", in: commented) == 0)
    }

    // MARK: - 소스 읽기

    /// `Sources/DesignSystem/Components/SelectRow.swift`(주석 줄 뺌).
    private static func selectRowSource() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem/Components/SelectRow.swift")
        return withoutCommentLines(try String(contentsOf: url, encoding: .utf8))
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

    /// 정규식이 잡은 곳의 글자 자리(`Character` 기준).
    private static func regexOffsets(of pattern: String, in text: String) -> [Int] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range, in: text).map { text.distance(from: text.startIndex, to: $0.lowerBound) }
        }
    }

    // MARK: - 괄호 블록

    private struct Block {
        let open: Int
        let close: Int
    }

    /// 짝 맞는 `{`…`}` 블록, 여는 자리 순. 문자열 리터럴과 주석 안의 괄호는 세지 않는다.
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

    private static func inner(_ block: Block, _ chars: [Character]) -> String {
        String(chars[(block.open + 1)..<block.close])
    }

    /// `marker`부터 그 뒤 처음 여는 `{`의 짝 닫는 `}`까지를 모두 뺀다.
    private static func removingBlocks(after marker: String, in source: String) -> String {
        var chars = Array(source)
        let target = Array(marker)
        while let start = (0..<max(chars.count - target.count + 1, 0)).first(where: {
            chars[$0..<($0 + target.count)].elementsEqual(target)
        }) {
            let end = start + target.count
            guard let block = braceBlocks(in: chars).first(where: { $0.open >= end }) else {
                chars.removeSubrange(start..<end)
                continue
            }
            chars.removeSubrange(start...block.close)
        }
        return String(chars)
    }
}
