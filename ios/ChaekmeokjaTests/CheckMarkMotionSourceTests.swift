import Foundation
import Testing

/// 고르기 표시가 기호를 바꿔 끼우지 않고 두 겹으로 그려지는지 소스(주석 줄 뺌)로 본다
/// (`2026-11-17-ios-review-motion` IOS-32).
@Suite
struct CheckMarkMotionSourceTests {
    @Test(
        "IOS-32 V10 DSCheckMark.swift(주석 줄 뺌)에 contentTransition 0번, ZStack 1번, scaleEffect( 1번, accessibilityReduceMotion 1번, \"circle\" 1번, \"checkmark.circle.fill\" 1번"
    )
    func checkMarkDrawsTwoLayers() throws {
        let source = try Self.source(
            at: "Packages/DesignSystem/Sources/DesignSystem/Components/DSCheckMark.swift"
        )
        #expect(Self.count(of: "contentTransition", in: source) == 0)
        #expect(Self.count(of: "ZStack", in: source) == 1)
        #expect(Self.count(of: "scaleEffect(", in: source) == 1)
        #expect(Self.count(of: "accessibilityReduceMotion", in: source) == 1)
        #expect(Self.count(of: "\"circle\"", in: source) == 1)
        #expect(Self.count(of: "\"checkmark.circle.fill\"", in: source) == 1)
    }

    @Test(
        "IOS-32 V12 ActionListView.swift, AgreementView.swift, BookDetailView.swift, HighlightDetailView.swift, ActionCard.swift에 DSCheckMark( 1번 이상, contentTransition 0번"
    )
    func otherScreensKeepDSCheckMark() throws {
        let paths = [
            "Chaekmeokja/Features/Actions/ActionListView.swift",
            "Chaekmeokja/Features/Agreement/AgreementView.swift",
            "Chaekmeokja/Features/BookDetail/BookDetailView.swift",
            "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift",
            "Packages/DesignSystem/Sources/DesignSystem/Components/ActionCard.swift",
        ]
        for path in paths {
            let source = try Self.source(at: path)
            #expect(Self.count(of: "DSCheckMark(", in: source) >= 1, "\(path)")
            #expect(Self.count(of: "contentTransition", in: source) == 0, "\(path)")
        }
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func source(at path: String) throws -> String {
        let text = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
