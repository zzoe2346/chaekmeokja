import Foundation
import Testing

@testable import Chaekmeokja

/// 컴포넌트 보기를 서재 왼쪽 위에서 개발 도구 시트로 옮긴 것(SEO-250). 툴바 자리는 화면 모델로 볼 수 없어 소스로 본다.
@Suite
struct DevToolsGallerySourceTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    @Test(
        "SEO-250 V8 서재 LibraryView.swift 주석 밖 코드 → ComponentGallery 0번, topBarLeading 1번(왼쪽 위는 앱 이름 AppWordmark만). 대조군: 가이드 버튼 openGuide() 1번 이상 그대로"
    )
    func libraryHasNoGalleryButton() throws {
        let code = try Self.codeWithoutComments("Chaekmeokja/Features/Library/LibraryView.swift")

        #expect(Self.count("ComponentGallery", in: code) == 0)
        #expect(Self.count("topBarLeading", in: code) == 1)
        #expect(Self.count("AppWordmark(", in: code) == 1)
        #expect(Self.count("model.openGuide()", in: code) >= 1)
    }

    @Test("SEO-250 V8 개발 도구 시트 DevToolsView.swift 주석 밖 코드 → ComponentGallery 1번 이상")
    func devToolsOpensGallery() throws {
        let code = try Self.codeWithoutComments("Chaekmeokja/DebugOnly/DevToolsView.swift")

        #expect(Self.count("ComponentGallery", in: code) >= 1)
    }

    @Test("SEO-250 V8 ScreenCatalog.entries → screen == .gallery 줄 1개 그대로(-screen gallery)")
    func catalogKeepsGalleryEntry() {
        let gallery = ScreenCatalog.entries.filter { $0.screen == .gallery }

        #expect(gallery.count == 1)
        #expect(gallery.first?.arguments == ["-screen", "gallery"])
    }

    // MARK: - 도우미

    /// `//` 주석(줄 전체와 줄 끝)과 `/* */` 주석을 뺀 소스.
    private static func codeWithoutComments(_ path: String) throws -> String {
        let source = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        let noBlock = source.replacingOccurrences(of: #"/\*[\s\S]*?\*/"#, with: "", options: .regularExpression)
        return noBlock.split(separator: "\n", omittingEmptySubsequences: false)
            .map { line in
                guard let range = line.range(of: #"(^|\s)//"#, options: .regularExpression) else { return String(line) }
                return String(line[..<range.lowerBound])
            }
            .joined(separator: "\n")
    }

    private static func count(_ word: String, in code: String) -> Int {
        code.components(separatedBy: word).count - 1
    }
}
