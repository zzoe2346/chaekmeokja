import Foundation
import Testing

@Suite
struct AppBundleTests {
    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    @Test("IOS-01 V1 앱 최소 iOS는 26.0이다")
    func minimumOSVersion() throws {
        let value = try #require(Bundle.main.object(forInfoDictionaryKey: "MinimumOSVersion") as? String)
        #expect(value == "26.0")
    }

    /// 테스트 호스트는 Debug 앱이라 Bundle.main이 Debug 값이다. IOS-01 V6를 대신한다.
    @Test("SEO-167 V1 Debug 앱 번들 ID는 com.chaekmeokja.app.dev, 보이는 이름은 인생문장 개발이다")
    func debugBundleIdentifierAndDisplayName() throws {
        let identifier = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIdentifier") as? String)
        let displayName = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        #expect(identifier == "com.chaekmeokja.app.dev")
        #expect(displayName == "인생문장 개발")
    }

    @Test("SEO-167 V2 앱 타깃 Release 설정은 com.chaekmeokja.app·인생문장 그대로, Debug 설정은 .dev·인생문장 개발이다")
    func projectBundleIdentifierAndDisplayName() throws {
        let project = try String(
            contentsOf: Self.iosRoot.appendingPathComponent("Chaekmeokja.xcodeproj/project.pbxproj"), encoding: .utf8)
        // 앱 타깃만 Config/Info.plist를 쓴다. 테스트 타깃(com.chaekmeokja.app.tests) 블록과 가른다.
        let appTarget = "INFOPLIST_FILE = Config/Info.plist;"
        let release = try #require(Self.configBlock(named: "Release", containing: appTarget, in: project))
        let debug = try #require(Self.configBlock(named: "Debug", containing: appTarget, in: project))

        #expect(Self.setting("PRODUCT_BUNDLE_IDENTIFIER", in: release) == "com.chaekmeokja.app")
        #expect(Self.setting("INFOPLIST_KEY_CFBundleDisplayName", in: release) == "인생문장")
        #expect(Self.setting("PRODUCT_BUNDLE_IDENTIFIER", in: debug) == "com.chaekmeokja.app.dev")
        #expect(Self.setting("INFOPLIST_KEY_CFBundleDisplayName", in: debug) == "인생문장 개발")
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

    /// 블록에서 `key = value;` 줄의 값. 따옴표는 벗긴다.
    private static func setting(_ key: String, in block: String) -> String? {
        for line in block.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\(key) = "), trimmed.hasSuffix(";") else { continue }
            var value = trimmed.dropFirst(key.count + 3).dropLast()
            if value.hasPrefix("\""), value.hasSuffix("\""), value.count >= 2 {
                value = value.dropFirst().dropLast()
            }
            return String(value)
        }
        return nil
    }
}
