import DesignSystem
import Foundation
import Testing

/// 감상이 없을 때 `FeelingSummary` 카드 안 줄 "이 문장에 감상 남기기"(SEO-252).
/// 줄 글자는 값(`Parts.leaveRowTitle`)으로, 줄 모양(연필, 꺾쇠, 칩 아님)과 늘 그리는 소제목은 소스(주석 줄 뺌)로 본다.
@MainActor
@Suite
struct FeelingSummaryLeaveRowTests {
    @Test(
        """
        SEO-252 V23 감상 nil인 FeelingSummary → parts.leaveRowTitle "이 문장에 감상 남기기", parts.header nil 그대로. \
        대조군: 감상이 있으면 leaveRowTitle nil, header "내 감상"
        """
    )
    func leaveRowOnlyWithoutFeeling() {
        let empty = FeelingSummary(
            title: "내 감상", editTitle: "고치기", emptyTitle: "이 문장에 감상 남기기", content: nil, onEdit: {})
        #expect(empty.parts.leaveRowTitle == "이 문장에 감상 남기기")
        #expect(empty.parts.header == nil)

        // 대조군
        let content = FeelingSummary.Content(levelName: "새겨짐", levelMeaning: nil, emotions: ["위로"], memo: nil)
        let filled = FeelingSummary(
            title: "내 감상", editTitle: "고치기", emptyTitle: "이 문장에 감상 남기기", content: content, onEdit: {})
        #expect(filled.parts.leaveRowTitle == nil)
        #expect(filled.parts.header == "내 감상")
    }

    @Test(
        """
        SEO-252 V24 FeelingSummary.swift 감상 남기기 줄 → Image(systemName: "pencil")을 그리는 선언 몸에 DSChevron( 1번 이상, \
        .dsCapsule() 0번, 소제목은 DSSectionHeader(title)(parts.header로 거르지 않음). \
        대조군: 같은 읽기가 옛 칩 버튼(systemImage: "pencil" + .dsCapsule())을 잡음
        """
    )
    func leaveRowIsCardRow() throws {
        let source = try Self.code()
        #expect(Self.count(of: "DSSectionHeader(title)", in: source) >= 1)
        #expect(Self.count(of: "DSSectionHeader(parts.header", in: source) == 0)
        let row = try #require(Self.declaration(containing: #"Image(systemName: "pencil")"#, in: source))
        #expect(Self.count(of: "DSChevron(", in: row) >= 1)
        #expect(Self.count(of: ".dsCapsule()", in: row) == 0)

        // 대조군: 옛 모양은 연필이 칩 버튼에 있고 꺾쇠 줄이 없다.
        #expect(Self.declaration(containing: #"Image(systemName: "pencil")"#, in: Self.oldShape) == nil)
        let chip = try #require(Self.declaration(containing: #"systemImage: "pencil""#, in: Self.oldShape))
        #expect(Self.count(of: ".dsCapsule()", in: chip) == 1)
        #expect(Self.count(of: "DSChevron(", in: chip) == 0)
    }

    /// SEO-233 모양: 감상이 없으면 "감상 남기기" 칩 버튼 하나.
    private static let oldShape = """
        private func editButton(_ title: String) -> some View {
            Button(title, systemImage: "pencil", action: onEdit)
                .dsCapsule()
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

    /// `needle`을 담은 가장 가까운 `func`·`var` 선언의 몸(`{`부터 짝 `}`까지). 없으면 nil.
    private static func declaration(containing needle: String, in text: String) -> String? {
        guard let found = text.range(of: needle) else { return nil }
        let before = text[..<found.lowerBound]
        let heads = ["func ", "var "].compactMap { before.range(of: $0, options: .backwards)?.lowerBound }
        guard let head = heads.max() else { return nil }
        let chars = Array(text[head...])
        guard let open = chars.firstIndex(of: "{") else { return nil }
        var depth = 0
        var index = open
        while index < chars.count {
            if chars[index] == "{" { depth += 1 }
            if chars[index] == "}" {
                depth -= 1
                if depth == 0 { return String(chars[open...index]) }
            }
            index += 1
        }
        return nil
    }
}
