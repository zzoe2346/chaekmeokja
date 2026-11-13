import Foundation
import Testing

/// QA9(2026-11-13 시뮬레이터)에서 고친 모양을 소스로 본다.
@Suite
struct QA9SourceTests {
    @Test(
        "IOS-10 QA9-01 WarningCard 아이콘 칸 폭 고정 → WarningCard.swift에 @ScaledMetric(relativeTo: .title3) 1번, .frame(width: iconWidth) 1번. 대조군: Image(systemName: parts.iconSymbol) 1번"
    )
    func warningCardIconWidth() throws {
        let source = try Self.source(at: "Packages/DesignSystem/Sources/DesignSystem/Components/WarningCard.swift")
        #expect(Self.count(of: "@ScaledMetric(relativeTo: .title3)", in: source) == 1)
        #expect(Self.count(of: ".frame(width: iconWidth)", in: source) == 1)

        // 대조군: 같은 셈이 아이콘 줄을 찾는다.
        #expect(Self.count(of: "Image(systemName: parts.iconSymbol)", in: source) == 1)
    }

    @Test(
        "REV-07 QA9-02 검은 바탕 원본 보기 3곳 다크 고정 → PhotoViewer.swift에 .environment(\\.colorScheme, .dark) 1번, ReviewView.swift 1번, CaptureView.swift 2번(원본 보기 전체, 확인 버튼). 대조군: PhotoViewer.swift에 Button(role: .close) 1번"
    )
    func photoViewersAreDark() throws {
        let dark = ".environment(\\.colorScheme, .dark)"
        let photo = try Self.source(at: "Chaekmeokja/Features/HighlightDetail/PhotoViewer.swift")
        let review = try Self.source(at: "Chaekmeokja/Features/Review/ReviewView.swift")
        let capture = try Self.source(at: "Chaekmeokja/Features/Capture/CaptureView.swift")
        #expect(Self.count(of: dark, in: photo) == 1)
        #expect(Self.count(of: dark, in: review) == 1)
        #expect(Self.count(of: dark, in: capture) == 2)

        // 대조군: 같은 셈이 닫기 버튼을 찾는다.
        #expect(Self.count(of: "Button(role: .close)", in: photo) == 1)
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
