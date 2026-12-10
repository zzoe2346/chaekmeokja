import Foundation
import Testing

/// 세 탭(서재, 내 문장, 해보기)의 큰 제목이 `.tabTitle(_:)` 글자만 쓰고, 모든 단계에서 같은 자리에 있으며,
/// 지운 탭 제목 그림이 코드와 에셋에 남지 않는지 앱 소스(주석 줄 뺌)로 본다(SEO-227).
/// 글꼴과 움직임 없음은 `DSTabTitleTests`(DesignSystem)가 본다.
@Suite
struct TabTitleSourceTests {
    @Test(
        "SEO-227 V6 앱과 패키지 소스(주석 줄 뺌)에 BookStackObject·HighlightPaperObject·CheckBadgeObject·.tabObject(·DSMotion.bounce·\"tab_ 그림 이름 0번, MainTabs/TabObjects.swift와 에셋 TabObjects/·tab_*.imageset 없음. 대조군: 같은 셈이 .tabTitle( 2번 이상, AppLogo.imageset 있음"
    )
    func removedPartsAreGone() throws {
        let files =
            try MovedCopy.swiftFiles(in: "Chaekmeokja")
            + MovedCopy.swiftFiles(in: "Packages").filter { $0.contains("/Sources/") && !$0.contains("/.build/") }
        #expect(files.count >= 50)

        var found: [String] = []
        var tabTitleUses = 0
        for file in files {
            let code = try MovedCopy.code(file)
            for word in Self.removedWords where code.contains(word) {
                found.append("\(file): \(word)")
            }
            tabTitleUses += MovedCopy.count(of: ".tabTitle(", in: code)
        }
        #expect(found == [], "\(found.joined(separator: "\n"))")
        #expect(!files.contains("Chaekmeokja/Features/MainTabs/TabObjects.swift"))

        let manager = FileManager.default
        let assets = MovedCopy.iosRoot.appendingPathComponent("Chaekmeokja/Resources/Assets.xcassets")
        #expect(!manager.fileExists(atPath: assets.appendingPathComponent("TabObjects").path))
        let walker = try #require(manager.enumerator(atPath: assets.path))
        let tabImages = walker.compactMap { $0 as? String }.filter {
            ($0 as NSString).lastPathComponent.hasPrefix("tab_") && $0.hasSuffix(".imageset")
        }
        #expect(tabImages == [], "\(tabImages)")

        // 대조군: 같은 읽기가 새 제목과 남는 에셋을 찾는다.
        #expect(tabTitleUses >= 2)
        #expect(manager.fileExists(atPath: assets.appendingPathComponent("AppLogo.imageset").path))
        #expect(Self.removedWords.filter { "        BookStackObject()".contains($0) } == ["BookStackObject"])
    }

    // MARK: - 소스 읽기

    /// 지운 탭 제목 그림, 그 수식어, 튀는 토큰, 그림 에셋 이름.
    private static let removedWords = [
        "BookStackObject", "HighlightPaperObject", "CheckBadgeObject", ".tabObject(", "DSMotion.bounce",
        "\"tab_book_", "\"tab_paper_", "\"tab_marker\"", "\"tab_badge\"", "\"tab_checkmark\"",
    ]
}
