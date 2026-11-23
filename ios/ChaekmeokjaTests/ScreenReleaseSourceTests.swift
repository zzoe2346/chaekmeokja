import Foundation
import Testing

/// `-screen`과 가짜 데이터가 Release 빌드에 들어가지 않는지 소스로 본다(SEO-134).
/// 실제 Release 바이너리 확인은 PR Verification의 `nm` 명령.
@Suite
struct ScreenReleaseSourceTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    @Test("SEO-134 V4 앱 타깃 Release 설정은 DebugOnly/Fakes의 가짜 파일을 빌드에서 빼고, Debug 설정은 빼지 않는다")
    func releaseExcludesDebugOnly() throws {
        let project = try String(
            contentsOf: Self.iosRoot.appendingPathComponent("Chaekmeokja.xcodeproj/project.pbxproj"), encoding: .utf8)
        let release = try #require(
            Self.configBlock(
                named: "Release", containing: "PRODUCT_BUNDLE_IDENTIFIER = com.chaekmeokja.app;", in: project))
        let debug = try #require(
            Self.configBlock(
                named: "Debug", containing: "PRODUCT_BUNDLE_IDENTIFIER = com.chaekmeokja.app;", in: project))
        // 동기화 폴더에서는 경로 패턴이 듣지 않아 파일 이름 패턴으로 뺀다.
        #expect(release.contains("EXCLUDED_SOURCE_FILE_NAMES = \"*Fakes.swift\";"))
        #expect(!debug.contains("EXCLUDED_SOURCE_FILE_NAMES"))

        // 패턴이 가짜 폴더의 파일을 모두 덮는다.
        let fakes = Self.iosRoot.appendingPathComponent("Chaekmeokja/DebugOnly/Fakes", isDirectory: true)
        let names = try FileManager.default.contentsOfDirectory(atPath: fakes.path).filter { $0.hasSuffix(".swift") }
        #expect(!names.isEmpty, "가짜 파일을 찾지 못했다")
        #expect(names.allSatisfy { $0.hasSuffix("Fakes.swift") }, "이름이 Fakes.swift로 끝나지 않는 가짜: \(names)")
    }

    @Test("SEO-134 V4 DebugOnly 폴더의 새 파일과 앱 진입점의 -screen 분기는 #if DEBUG 안에 있다")
    func debugOnlyIsGuarded() throws {
        let folder = Self.iosRoot.appendingPathComponent("Chaekmeokja/DebugOnly", isDirectory: true)
        let screenFiles = ["Screen.swift", "ScreenLaunch.swift"]
        for name in screenFiles {
            let source = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            let lines = source.split(separator: "\n", omittingEmptySubsequences: true)
            #expect(lines.first == "#if DEBUG", "\(name) 첫 줄이 #if DEBUG가 아니다")
            #expect(lines.last == "#endif", "\(name) 끝 줄이 #endif가 아니다")
        }

        let app = try String(
            contentsOf: Self.iosRoot.appendingPathComponent("Chaekmeokja/App/ChaekmeokjaApp.swift"), encoding: .utf8)
        var insideDebug = false
        var screenUses = 0
        for line in app.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line == "#if DEBUG" { insideDebug = true }
            if line == "#endif" || line == "#else" { insideDebug = false }
            if line.contains("Screen(") || line.contains("ScreenLaunch") {
                screenUses += 1
                #expect(insideDebug, "#if DEBUG 밖에서 -screen을 쓴다: \(line)")
            }
        }
        #expect(screenUses > 0, "앱 진입점에서 -screen 분기를 찾지 못했다")
    }

    /// 이름이 `name`이고 `marker`를 담은 XCBuildConfiguration 블록.
    private static func configBlock(named name: String, containing marker: String, in project: String) -> String? {
        let blocks = project.components(separatedBy: "isa = XCBuildConfiguration;")
        return blocks.first { block in
            guard let end = block.range(of: "name = ") else { return false }
            let rest = block[end.upperBound...]
            return block.contains(marker) && rest.hasPrefix("\(name);")
        }
    }
}
