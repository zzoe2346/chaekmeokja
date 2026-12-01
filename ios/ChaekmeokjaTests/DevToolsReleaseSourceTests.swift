import Foundation
import Testing

/// 개발 도구 버튼과 시트가 Release 빌드에 들어가지 않는지 소스로 본다(SEO-250).
@Suite
struct DevToolsReleaseSourceTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    @Test("SEO-250 V2 DebugOnly의 DevOverlay.swift와 DevToolsView.swift는 첫 줄 #if DEBUG, 끝 줄 #endif이고 비어 있지 않다")
    func devToolsFilesAreGuarded() throws {
        let folder = Self.iosRoot.appendingPathComponent("Chaekmeokja/DebugOnly", isDirectory: true)
        for name in ["DevOverlay.swift", "DevToolsView.swift"] {
            let source = try String(contentsOf: folder.appendingPathComponent(name), encoding: .utf8)
            let lines = source.split(separator: "\n", omittingEmptySubsequences: true)
            #expect(lines.first == "#if DEBUG", "\(name) 첫 줄이 #if DEBUG가 아니다")
            #expect(lines.last == "#endif", "\(name) 끝 줄이 #endif가 아니다")
            #expect(lines.count > 2, "\(name)에 코드가 없다")
        }
        // DevToolsModel이 이 두 파일 밖(가드 없는 곳)에 있지 않다.
        let devOverlay = try String(contentsOf: folder.appendingPathComponent("DevOverlay.swift"), encoding: .utf8)
        let devTools = try String(contentsOf: folder.appendingPathComponent("DevToolsView.swift"), encoding: .utf8)
        #expect(devOverlay.contains("enum DevOverlay"))
        #expect((devOverlay + devTools).contains("class DevToolsModel"))
    }

    @Test("SEO-250 V2 앱 진입점 ChaekmeokjaApp.swift에서 DevOverlay를 1번 이상 쓰고, 쓰는 줄은 모두 #if DEBUG 안(#else 밖)이다")
    func appEntryUsesOverlayOnlyInDebug() throws {
        let app = try String(
            contentsOf: Self.iosRoot.appendingPathComponent("Chaekmeokja/App/ChaekmeokjaApp.swift"), encoding: .utf8)
        // 열린 #if마다 "지금 DEBUG 쪽인지"를 쌓는다.
        var stack: [Bool] = []
        var uses = 0
        for line in app.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("#if ") {
                stack.append(line == "#if DEBUG")
                continue
            }
            if line.hasPrefix("#elseif") || line == "#else" {
                if !stack.isEmpty { stack[stack.count - 1] = false }
                continue
            }
            if line == "#endif" {
                _ = stack.popLast()
                continue
            }
            if line.contains("DevOverlay") || line.contains("DevTools") {
                uses += 1
                #expect(stack.contains(true), "#if DEBUG 밖에서 개발 도구를 쓴다: \(line)")
            }
        }
        #expect(uses > 0, "앱 진입점에서 DevOverlay를 찾지 못했다")
    }
}
