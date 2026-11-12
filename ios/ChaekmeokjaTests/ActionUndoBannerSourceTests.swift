import Foundation
import Testing

@Suite
struct ActionUndoBannerSourceTests {
    @Test(
        "MY-09 V16 ActionListView에 AccessibilityNotification.Announcement 1번 이상, accessibilityVoiceOverEnabled 1번 이상, Button(\"닫기\", systemImage: \"xmark\") 1번"
    )
    func listViewAnnouncesAndClosesBanner() throws {
        let view = try Self.source("Chaekmeokja/Features/Actions/ActionListView.swift")

        #expect(Self.count(of: "AccessibilityNotification.Announcement", in: view) >= 1)
        #expect(Self.count(of: "accessibilityVoiceOverEnabled", in: view) >= 1)
        #expect(Self.count(of: "Button(\"닫기\", systemImage: \"xmark\")", in: view) == 1)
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
