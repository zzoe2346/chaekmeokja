import Foundation
import Testing

@testable import Chaekmeokja

/// 앱 이름은 "인생문장". 번들 ID와 코드 이름은 그대로다.
@Suite
struct AppRebrandTests {
    // MARK: - Done when 1: 홈 화면 이름

    /// 테스트 호스트는 Debug 앱이라 Bundle.main이 Debug 값이다.
    @Test(
        "SEO-200 V1 앱 홈 화면 이름 → 지금 Debug 앱은 \"인생문장 개발\", 앱 타깃 Release 설정은 \"인생문장\"·Debug 설정은 \"인생문장 개발\""
    )
    func homeScreenNames() throws {
        let displayName = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        #expect(displayName == "인생문장 개발")

        let project = try Self.read("Chaekmeokja.xcodeproj/project.pbxproj")
        let release = try #require(Self.configBlock(named: "Release", containing: Self.appTarget, in: project))
        let debug = try #require(Self.configBlock(named: "Debug", containing: Self.appTarget, in: project))
        #expect(Self.setting("INFOPLIST_KEY_CFBundleDisplayName", in: release) == "인생문장")
        #expect(Self.setting("INFOPLIST_KEY_CFBundleDisplayName", in: debug) == "인생문장 개발")
    }

    // MARK: - Done when 4: 화면 문구

    @Test(
        "SEO-200 V5 화면 문구 카탈로그(키와 모든 언어 값)와 Info.plist 문자열 값 → \"책먹자\" 0번 / 대조군: \"인생문장\" 1번 이상, 카탈로그 값이 100개 넘게 읽힘"
    )
    func catalogAndInfoPlistUseNewName() throws {
        let catalog = try #require(
            try JSONSerialization.jsonObject(
                with: Data(Self.read("Chaekmeokja/Resources/Localizable.xcstrings").utf8)) as? [String: Any])
        let strings = try #require(catalog["strings"] as? [String: Any])
        var texts = Array(strings.keys)
        for entry in strings.values {
            Self.collectStrings(in: entry, into: &texts)
        }
        #expect(texts.count > 100)

        let plistText = try Self.read("Config/Info.plist")
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
            .joined(separator: "\n")
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: Data(plistText.utf8), format: nil) as? [String: Any])
        var plistValues: [String] = []
        Self.collectStrings(in: plist, into: &plistValues)
        #expect(plistValues.contains("LaunchLogo"))
        texts += plistValues

        let old = texts.filter { $0.contains("책먹자") }
        #expect(old.isEmpty, "\(old)")
        #expect(texts.contains { $0.contains("인생문장") })
    }

    @Test(
        "SEO-200 V6 앱 Swift 소스(ios/Chaekmeokja, 주석 뺌)와 빌드된 앱 Info 사전의 문자열 → \"책먹자\" 0번 / 대조군: 같은 읽기로 LaunchingView의 \"LaunchLogo\"와 Info 사전의 \"LaunchLogo\"는 찾음"
    )
    func swiftSourcesAndBuiltInfoHaveNoOldName() throws {
        var found: [String] = []
        var readFiles = 0
        for path in try CopySupport.swiftFiles(under: DSSource.appURL) {
            let code = DSSource.code(try Self.read("Chaekmeokja/\(path)"))
            readFiles += 1
            if code.contains("책먹자") {
                found.append(path)
            }
        }
        #expect(found.isEmpty, "\(found)")
        #expect(readFiles > 50)
        let launching = DSSource.code(try Self.read("Chaekmeokja/Features/Launch/LaunchingView.swift"))
        #expect(launching.contains("\"LaunchLogo\""))

        var infoValues: [String] = []
        Self.collectStrings(in: Bundle.main.infoDictionary ?? [:], into: &infoValues)
        Self.collectStrings(in: Bundle.main.localizedInfoDictionary ?? [:], into: &infoValues)
        let old = infoValues.filter { $0.contains("책먹자") }
        #expect(old.isEmpty, "\(old)")
        #expect(infoValues.contains("LaunchLogo"))
    }

    // MARK: - Done when 5: 그대로 두는 이름

    @Test(
        "SEO-200 V7 번들 ID와 코드 이름 → Release com.chaekmeokja.app·Debug com.chaekmeokja.app.dev, 지금 앱 .dev, 타깃 Chaekmeokja·ChaekmeokjaTests, 실행 파일 Chaekmeokja, 폴더 Chaekmeokja, 타입 Chaekmeokja.ChaekmeokjaApp"
    )
    func bundleIdentifiersAndCodeNamesStay() throws {
        let identifier = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIdentifier") as? String)
        #expect(identifier == "com.chaekmeokja.app.dev")

        let project = try Self.read("Chaekmeokja.xcodeproj/project.pbxproj")
        let release = try #require(Self.configBlock(named: "Release", containing: Self.appTarget, in: project))
        let debug = try #require(Self.configBlock(named: "Debug", containing: Self.appTarget, in: project))
        #expect(Self.setting("PRODUCT_BUNDLE_IDENTIFIER", in: release) == "com.chaekmeokja.app")
        #expect(Self.setting("PRODUCT_BUNDLE_IDENTIFIER", in: debug) == "com.chaekmeokja.app.dev")
        #expect(Self.nativeTargetNames(in: project) == ["Chaekmeokja", "ChaekmeokjaTests"])

        #expect(Bundle.main.executableURL?.lastPathComponent == "Chaekmeokja")
        var isDirectory: ObjCBool = false
        let folder = Self.iosRoot.appendingPathComponent("Chaekmeokja").path
        #expect(FileManager.default.fileExists(atPath: folder, isDirectory: &isDirectory) && isDirectory.boolValue)
        #expect(String(reflecting: ChaekmeokjaApp.self) == "Chaekmeokja.ChaekmeokjaApp")
    }

    // MARK: - 경로·읽기

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    /// 앱 타깃만 Config/Info.plist를 쓴다. 테스트 타깃 블록과 가른다.
    private static let appTarget = "INFOPLIST_FILE = Config/Info.plist;"

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// 사전·배열 안의 모든 문자열 값.
    private static func collectStrings(in node: Any, into result: inout [String]) {
        if let text = node as? String {
            result.append(text)
        } else if let dict = node as? [String: Any] {
            for value in dict.values {
                collectStrings(in: value, into: &result)
            }
        } else if let array = node as? [Any] {
            for value in array {
                collectStrings(in: value, into: &result)
            }
        }
    }

    // MARK: - project.pbxproj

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

    /// PBXNativeTarget 블록마다 `name = …;` 값(정렬).
    private static func nativeTargetNames(in project: String) -> [String] {
        project.components(separatedBy: "isa = PBXNativeTarget;").dropFirst().compactMap { block in
            for line in block.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix("name = "), trimmed.hasSuffix(";") {
                    return String(trimmed.dropFirst("name = ".count).dropLast())
                }
            }
            return nil
        }.sorted()
    }
}
