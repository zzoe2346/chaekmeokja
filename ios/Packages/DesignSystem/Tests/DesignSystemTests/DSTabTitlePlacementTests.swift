import Foundation
import Testing

/// 탭 큰 제목이 윗줄 왼쪽에 있고 유리 배경이 없는지(SEO-252). 자리는 `DSTabTitle.swift` 소스(주석 줄 뺌)로 본다.
/// 대조군은 SEO-227 모양(시스템 큰 제목 자리 `.largeTitle`에 그리던 것)이다.
@Suite
struct DSTabTitlePlacementTests {
    @Test(
        """
        SEO-252 V1 탭 큰 제목 자리 → DSTabTitle.swift에 ToolbarItem(placement: .topBarLeading) 1번, \
        placement: .largeTitle 0번, .navigationBarTitleDisplayMode(.inline) 1번, .toolbar(removing: .title) 1번. \
        대조군: SEO-227 모양에서는 .largeTitle 1번, 나머지 0번
        """
    )
    func tabTitleSitsOnTopBarLeading() throws {
        let source = try Self.code(Self.tabTitleFile)

        #expect(Self.count(of: "ToolbarItem(placement: .topBarLeading)", in: source) == 1)
        #expect(Self.count(of: "placement: .largeTitle", in: source) == 0)
        #expect(Self.count(of: ".navigationBarTitleDisplayMode(.inline)", in: source) == 1)
        #expect(Self.count(of: ".toolbar(removing: .title)", in: source) == 1)

        // 대조군: 같은 셈이 시스템 큰 제목 자리에 그리던 모양을 가른다.
        #expect(Self.count(of: "ToolbarItem(placement: .topBarLeading)", in: Self.largeTitleShape) == 0)
        #expect(Self.count(of: "placement: .largeTitle", in: Self.largeTitleShape) == 1)
        #expect(Self.count(of: ".navigationBarTitleDisplayMode(.inline)", in: Self.largeTitleShape) == 0)
        #expect(Self.count(of: ".toolbar(removing: .title)", in: Self.largeTitleShape) == 0)
    }

    @Test(
        """
        SEO-252 V2 큰 제목 글자 둘레 → DSTabTitle.swift의 .topBarLeading 항목 식에 .sharedBackgroundVisibility(.hidden) \
        1번(유리 배경 끔). 대조군: SEO-227 모양과 끄지 않은 윗줄 왼쪽 항목에서는 0번
        """
    )
    func tabTitleHasNoGlassBackground() throws {
        let source = try Self.code(Self.tabTitleFile)
        let item = try #require(Self.toolbarItem(after: "ToolbarItem(placement: .topBarLeading)", in: source))
        #expect(Self.count(of: ".sharedBackgroundVisibility(.hidden)", in: item) == 1)

        // 대조군: 유리 배경을 끄지 않은 모양은 잡지 않는다.
        #expect(Self.count(of: ".sharedBackgroundVisibility(.hidden)", in: Self.largeTitleShape) == 0)
        let glass = try #require(
            Self.toolbarItem(after: "ToolbarItem(placement: .topBarLeading)", in: Self.glassShape))
        #expect(Self.count(of: ".sharedBackgroundVisibility(.hidden)", in: glass) == 0)
        let hidden = try #require(
            Self.toolbarItem(after: "ToolbarItem(placement: .topBarLeading)", in: Self.hiddenShape))
        #expect(Self.count(of: ".sharedBackgroundVisibility(.hidden)", in: hidden) == 1)
    }

    // MARK: - 대조군 모양

    /// SEO-227 모양: 시스템 큰 제목 자리에 그린다.
    private static let largeTitleShape = """
        content
            .toolbar {
                if isShown {
                    ToolbarItem(placement: .largeTitle) {
                        DSTabTitleText(title: title)
                    }
                }
            }
        """

    /// 윗줄 왼쪽에 두지만 유리 배경을 끄지 않은 모양.
    private static let glassShape = """
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    DSTabTitleText(title: title)
                }
            }
            .sharedBackgroundVisibility(.hidden)
        """

    /// 윗줄 왼쪽 항목에 유리 배경을 끈 모양.
    private static let hiddenShape = """
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    DSTabTitleText(title: title)
                }
                .sharedBackgroundVisibility(.hidden)
            }
        """

    // MARK: - 소스 읽기

    private static var tabTitleFile: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem/Components/DSTabTitle.swift")
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀 글.
    private static func code(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `head`의 뒤 클로저 `{ … }`와 그 뒤에 붙은 `.수식어(…)` 사슬까지. 없으면 nil.
    private static func toolbarItem(after head: String, in text: String) -> String? {
        guard let start = text.range(of: head) else { return nil }
        let chars = Array(text[start.upperBound...])
        guard let open = chars.firstIndex(of: "{") else { return nil }
        var index = closing(chars, from: open) + 1
        while true {
            var next = index
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count, chars[next] == "." else { break }
            guard let paren = chars[next...].firstIndex(of: "(") else { break }
            index = closing(chars, from: paren) + 1
        }
        return head + String(chars[0..<min(index, chars.count)])
    }

    /// `start`의 여는 괄호와 짝인 닫는 괄호 자리. 짝이 없으면 끝.
    private static func closing(_ chars: [Character], from start: Int) -> Int {
        var depth = 0
        var index = start
        while index < chars.count {
            switch chars[index] {
            case "(", "{", "[": depth += 1
            case ")", "}", "]":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
            index += 1
        }
        return chars.count - 1
    }
}
