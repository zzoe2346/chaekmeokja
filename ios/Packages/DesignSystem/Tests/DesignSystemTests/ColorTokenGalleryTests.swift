import Foundation
import Testing

/// 새 색 토큰이 컴포넌트 보기(`Sources/DesignSystem/Gallery/`)에 견본으로 보이는지 소스(주석 줄 뺌)로 본다(SEO-160).
@Suite
struct ColorTokenGalleryTests {
    private static let newColorTokens = [
        "camera", "onCamera", "onCameraSecondary", "onCameraTertiary", "cameraScrimLight", "cameraScrim",
        "cameraScrimHeavy", "highlighter", "highlighterTip", "launchBackground", "logoBackground",
    ]

    @Test(
        "SEO-160 V8 Gallery/ 소스 → 새 색 토큰 11개(camera…logoBackground)가 DSColor.이름으로 각각 1번 이상. 대조군: 같은 셈이 갤러리가 쓰는 DSColor.inkSecondary를 찾고, DSColor.camera가 DSColor.cameraScrim 안에서 세이지 않음"
    )
    func newColorTokensAppearInGallery() throws {
        let files = try Self.galleryFiles()
        #expect(!files.isEmpty, "Gallery/ 소스 파일을 찾지 못했다")
        let gallery =
            try files
            .map { Self.withoutCommentLines(try String(contentsOf: $0, encoding: .utf8)) }
            .joined(separator: "\n")

        var missing: [String] = []
        for name in Self.newColorTokens where Self.tokenCount(name, in: gallery) == 0 {
            missing.append(name)
        }
        #expect(missing.isEmpty, "갤러리에 없는 색 토큰: \(missing)")

        // 대조군: 같은 셈이 이미 있는 토큰을 찾고, 앞이 같은 다른 이름은 세지 않는다.
        #expect(Self.tokenCount("inkSecondary", in: gallery) >= 1)
        #expect(Self.tokenCount("camera", in: "DSColor.cameraScrim DSColor.cameraScrimHeavy") == 0)
        #expect(Self.tokenCount("camera", in: ".background(DSColor.camera)") == 1)
    }

    /// `DSColor.이름`이 단어 경계로 끝나는 횟수.
    private static func tokenCount(_ name: String, in text: String) -> Int {
        let pattern = #"\bDSColor\."# + name + #"\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// `Sources/DesignSystem/Gallery/` 아래 `.swift` 파일.
    private static func galleryFiles() throws -> [URL] {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
        let gallery = packageRoot.appendingPathComponent("Sources/DesignSystem/Gallery", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: gallery, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }
}
