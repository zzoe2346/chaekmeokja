import Foundation
import Testing

/// 감상 칸 `FeelingSummary`의 머리가 카드(surface 면) 밖 `DSSectionHeader`인지(SEO-252).
/// 머리 값(`Parts.header`)은 `FeelingSummaryTests`가 보고, 여기서는 소스(주석 줄 뺌)로 자리만 본다.
@Suite
struct FeelingSummaryHeaderTests {
    @Test(
        """
        SEO-252 V17 FeelingSummary.swift → DSSectionHeader( 1번 이상, 옛 소제목 모양(.sectionTitle + inkSecondary) 0개, \
        .background(DSColor.surface 를 단 카드 식 안에 DSSectionHeader(·headerText(·parts.header 0번. \
        대조군: 같은 읽기가 머리를 카드 안에 둔 옛 모양에서 찾음
        """
    )
    func headerSitsOutsideCard() throws {
        let source = try Self.code()
        #expect(Self.count(of: "DSSectionHeader(", in: source) >= 1)
        #expect(Self.oldStyleCount(in: source) == 0)
        let card = try #require(Self.cardExpression(in: source))
        #expect(Self.found(Self.headerWords, in: card) == [])

        // 대조군: 머리를 카드 안에 그리던 SEO-233 모양을 잡는다.
        #expect(Self.oldStyleCount(in: Self.oldShape) == 1)
        let oldCard = try #require(Self.cardExpression(in: Self.oldShape))
        #expect(Self.found(Self.headerWords, in: oldCard) == ["headerText(", "parts.header"])
        // 대조군: 카드 밖 머리는 카드 식에 넣지 않는다.
        let outside = try #require(Self.cardExpression(in: Self.newShape))
        #expect(Self.found(Self.headerWords, in: outside) == [])
        #expect(Self.count(of: "DSSectionHeader(", in: Self.newShape) == 1)
    }

    private static let headerWords = ["DSSectionHeader(", "headerText(", "parts.header"]

    /// SEO-233 모양: 머리가 surface 카드 안에 있다.
    private static let oldShape = """
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                if let header = parts.header {
                    headerText(header)
                }
                editButton(parts.buttonTitle)
            }
            .padding(DSSpacing.s4)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        }

        private func headerText(_ header: String) -> some View {
            Text(header)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.inkSecondary)
        }
        """

    /// 머리를 카드 밖에 둔 모양.
    private static let newShape = """
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let header = parts.header {
                DSSectionHeader(header)
            }
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                editButton(parts.buttonTitle)
            }
            .padding(DSSpacing.s4)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        }
        """

    // MARK: - 소스 읽기

    private static func code() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem/Components/FeelingSummary.swift")
        return try String(contentsOf: url, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    private static func found(_ words: [String], in text: String) -> [String] {
        words.filter { text.contains($0) }
    }

    /// `.dsTextStyle(.sectionTitle)` 바로 다음 줄이 `.foregroundStyle(DSColor.inkSecondary)`인 수.
    private static func oldStyleCount(in text: String) -> Int {
        let pattern = #"\.dsTextStyle\(\.sectionTitle\)\s*\n\s*\.foregroundStyle\(DSColor\.inkSecondary\)"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// `.background(DSColor.surface`를 단 식: 그 줄에서 거꾸로 올라가, 같은 깊이에서 `.`으로 시작하지 않는 첫 줄까지.
    private static func cardExpression(in text: String) -> String? {
        guard let background = text.range(of: ".background(DSColor.surface") else { return nil }
        let chars = Array(text[..<background.lowerBound])
        var depth = 0
        var index = chars.count - 1
        var start = 0
        while index >= 0 {
            let char = chars[index]
            if char == ")" || char == "}" || char == "]" {
                depth += 1
            } else if char == "(" || char == "{" || char == "[" {
                if depth == 0 {
                    start = index + 1
                    break
                }
                depth -= 1
            } else if char == "\n", depth == 0 {
                let rest = String(chars[(index + 1)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty, !rest.hasPrefix(".") {
                    start = index + 1
                    break
                }
            }
            index -= 1
        }
        return String(chars[start...]) + String(text[background.lowerBound...].prefix { $0 != "\n" })
    }
}
