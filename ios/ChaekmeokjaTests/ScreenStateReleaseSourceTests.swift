import Foundation
import Testing

/// `-state`·카탈로그와 새 가짜가 Release 빌드에 들어가지 않는지 소스로 본다(SEO-222).
/// 소스 글자 확인이라 약하다. 실제 Release 바이너리 확인은 PR Verification의 `nm` 명령.
@Suite
struct ScreenStateReleaseSourceTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    private static var debugOnly: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/DebugOnly", isDirectory: true)
    }

    /// 첫 줄이 `#if DEBUG`, 끝 줄이 `#endif`인지.
    private static func isGuarded(_ source: String) -> Bool {
        let lines = source.split(separator: "\n", omittingEmptySubsequences: true)
        return lines.first == "#if DEBUG" && lines.last == "#endif"
    }

    @Test("SEO-222 V7 DebugOnly의 ScreenState.swift, ScreenCatalog.swift는 #if DEBUG로 시작해 #endif로 끝난다")
    func newScreenFilesAreGuarded() throws {
        for name in ["ScreenState.swift", "ScreenCatalog.swift"] {
            let source = try String(contentsOf: Self.debugOnly.appendingPathComponent(name), encoding: .utf8)
            #expect(Self.isGuarded(source), "\(name)이 #if DEBUG … #endif로 감싸이지 않았다")
        }
    }

    @Test("SEO-222 V7 DebugOnly 아래 Swift 파일은 이름이 Fakes.swift로 끝나거나 #if DEBUG … #endif로 감싸였다")
    func everyDebugOnlyFileIsExcludedOrGuarded() throws {
        let enumerator = try #require(
            FileManager.default.enumerator(at: Self.debugOnly, includingPropertiesForKeys: nil))
        var checked = 0
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            checked += 1
            if url.lastPathComponent.hasSuffix("Fakes.swift") { continue }
            let source = try String(contentsOf: url, encoding: .utf8)
            #expect(Self.isGuarded(source), "Release에 들어가는 DebugOnly 파일: \(url.lastPathComponent)")
        }
        #expect(checked > 0, "DebugOnly 파일을 찾지 못했다")
    }

    @Test("SEO-222 V7 앱 진입점은 ScreenCatalog를 쓰고, 그 줄은 모두 #if DEBUG 안에 있다")
    func appEntryUsesCatalogOnlyInDebug() throws {
        let app = try String(
            contentsOf: Self.iosRoot.appendingPathComponent("Chaekmeokja/App/ChaekmeokjaApp.swift"), encoding: .utf8)
        var insideDebug = false
        var catalogUses = 0
        for line in app.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line == "#if DEBUG" { insideDebug = true }
            if line == "#endif" || line == "#else" { insideDebug = false }
            if line.contains("ScreenCatalog") || line.contains("ScreenState") {
                catalogUses += 1
                #expect(insideDebug, "#if DEBUG 밖에서 카탈로그나 -state를 쓴다: \(line)")
            }
        }
        #expect(catalogUses > 0, "앱 진입점에서 ScreenCatalog를 찾지 못했다")
    }
}
