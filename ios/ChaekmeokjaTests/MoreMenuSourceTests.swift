import Foundation
import Testing

@Suite
struct MoreMenuSourceTests {
    @Test(
        "MY-05 V13 HighlightDetailView·BookDetailView·ActionDetailView 각각에 Menu(\"더 보기\", systemImage: \"ellipsis\") 1번 / HighlightDetailView에 .disabled(!model.isMenuEnabled) 1번. 대조군: BookDetailView에 .disabled(!model.isMenuEnabled) 1번"
    )
    func detailMenusShareLabel() throws {
        let menuLabel = "Menu(\"더 보기\", systemImage: \"ellipsis\")"
        let menuDisabled = ".disabled(!model.isMenuEnabled)"

        let highlight = try Self.source("Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift")
        let book = try Self.source("Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        let action = try Self.source("Chaekmeokja/Features/ActionDetail/ActionDetailView.swift")

        #expect(Self.count(of: menuLabel, in: highlight) == 1)
        #expect(Self.count(of: menuLabel, in: book) == 1)
        #expect(Self.count(of: menuLabel, in: action) == 1)

        #expect(Self.count(of: menuDisabled, in: highlight) == 1)

        // 대조군: 같은 셈이 책 상세의 메뉴 끄기는 찾는다.
        #expect(Self.count(of: menuDisabled, in: book) == 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 소스 글. 주석 줄은 뺀다.
    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let file = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: file, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
