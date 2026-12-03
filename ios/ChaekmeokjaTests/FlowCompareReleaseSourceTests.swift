import Foundation
import Testing

/// 시제품·프로덕션 비교와 그 가짜가 Release 빌드에 들어가지 않는지 소스로 본다(SEO-285).
/// 소스 글자 확인이라 약하다. 가짜 파일 이름 패턴은 `ScreenReleaseSourceTests`가, `#if DEBUG` 가드는
/// `ScreenStateReleaseSourceTests`·`DevToolsReleaseSourceTests`가 함께 본다.
@Suite
struct FlowCompareReleaseSourceTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    private static var appSource: URL {
        iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
    }

    @Test(
        "SEO-285 V5 비교 가짜 DebugOnly/Fakes/FlowCompareFakes.swift가 있고(Release에서 빠지는 이름), FlowCompareStage는 #if DEBUG로 감싼 DevToolsView.swift에 있다"
    )
    func fakesAndStageAreDebugOnly() throws {
        let fakes = Self.appSource.appendingPathComponent("DebugOnly/Fakes/FlowCompareFakes.swift")
        #expect(FileManager.default.fileExists(atPath: fakes.path), "FlowCompareFakes.swift가 없다")

        let devTools = try String(
            contentsOf: Self.appSource.appendingPathComponent("DebugOnly/DevToolsView.swift"), encoding: .utf8)
        let lines = devTools.split(separator: "\n", omittingEmptySubsequences: true)
        #expect(lines.first == "#if DEBUG")
        #expect(lines.last == "#endif")
        #expect(devTools.contains("enum FlowCompareStage"))
    }
}
