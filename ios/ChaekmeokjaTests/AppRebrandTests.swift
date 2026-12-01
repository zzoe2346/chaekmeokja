import CoreGraphics
import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 앱 이름을 "인생문장"으로 바꾸기(SEO-200). 번들 ID와 코드 이름은 그대로다.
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

    // MARK: - Done when 2: 아이콘 (두 줄 "인생 / 문장.", PR #538)

    @Test(
        "SEO-200 V2 AppIcon.icon → 바탕 automatic-gradient #111111, 묶음 하나·층 셋(인생, 문장, 점), 인생·문장 fill.solid 흰색, 점 #4fa476, specular true, shadow neutral 0.5, 층마다 image-name 파일이 Assets/에 있음"
    )
    func iconIsTwoLineWordmark() throws {
        let icon = try #require(
            try JSONSerialization.jsonObject(with: Data(Self.read(Self.iconJSON).utf8)) as? [String: Any])

        let fill = try #require(icon["fill"] as? [String: Any])
        #expect(fill["automatic-gradient"] as? String == "extended-srgb:0.06667,0.06667,0.06667,1.00000")

        let groups = try #require(icon["groups"] as? [[String: Any]])
        #expect(groups.count == 1)
        let group = try #require(groups.first)
        #expect(group["specular"] as? Bool == true)
        let shadow = try #require(group["shadow"] as? [String: Any])
        #expect(shadow["kind"] as? String == "neutral")
        #expect(shadow["opacity"] as? Double == 0.5)

        let layers = try #require(group["layers"] as? [[String: Any]])
        #expect(layers.map { $0["name"] as? String } == ["인생", "문장", "점"])
        let solids = layers.map { ($0["fill"] as? [String: Any])?["solid"] as? String }
        #expect(
            solids == [
                "extended-srgb:1.00000,1.00000,1.00000,1.00000",
                "extended-srgb:1.00000,1.00000,1.00000,1.00000",
                "extended-srgb:0.30980,0.64314,0.46275,1.00000",
            ])

        let assets = Self.iosRoot.appendingPathComponent("Chaekmeokja/Resources/AppIcon.icon/Assets")
        for layer in layers {
            let imageName = try #require(layer["image-name"] as? String)
            #expect(
                FileManager.default.fileExists(atPath: assets.appendingPathComponent(imageName).path), "\(imageName)")
        }
    }

    /// 로그인 로고는 새 아이콘 그림 그대로다(SEO-262). 점 자리는 아이콘 그림(1024) 기준 (825, 767).
    @Test(
        "SEO-200 V3 로그인 로고(AppLogo) → 새 아이콘 그림: 네 모서리 #111111, 흰 글자 있음, (825, 767)/1024 자리 초록 #4fa476 점 (SEO-262) / 대조군: #111111 단색 그림에는 흰 글자도 초록 점도 없음"
    )
    func signInLogoIsTheIcon() throws {
        let logo = try #require(Self.bundleImage("AppLogo", scale: 3))
        let bitmap = try #require(Bitmap(logo, width: 256, height: 256))

        for (x, y) in [(2, 2), (253, 2), (2, 253), (253, 253)] {
            #expect(Self.isNear(bitmap.pixel(x, y), Self.iconBlack), "(\(x), \(y))의 색 \(bitmap.pixel(x, y))")
        }
        #expect(Self.count(in: bitmap, near: Self.white) > 0)
        let dot = bitmap.pixel(825 * 256 / 1024, 767 * 256 / 1024)
        #expect(Self.isNear(dot, Self.dotGreen), "점 자리 색 \(dot)")

        // 대조군
        let solid = Bitmap(filledWith: Self.iconBlack, width: 256, height: 256)
        #expect(Self.count(in: solid, near: Self.white) == 0)
        #expect(Self.count(in: solid, near: Self.dotGreen) == 0)
    }

    // MARK: - Done when 3: 시작·로그인 로고

    @Test(
        "SEO-200 V4 시작 화면 로고(LaunchLogo @2x·@3x) → 라이트는 바탕 투명·먹색 #17201B 글자·초록 #4fa476 점, 다크는 흰 #ECEFEA 글자·초록 점, 화면은 SignInView AppLogo·LaunchingView LaunchLogo (SEO-262) / 대조군: 라이트 그림에는 흰 글자, 다크 그림에는 먹색 글자 없음"
    )
    func launchLogoIsTheWordmark() throws {
        let signIn = DSSource.code(try Self.read("Chaekmeokja/Features/SignIn/SignInView.swift"))
        #expect(DSSource.count(of: "Image(\"AppLogo\")", in: signIn) == 1)
        let launching = DSSource.code(try Self.read("Chaekmeokja/Features/Launch/LaunchingView.swift"))
        #expect(DSSource.count(of: "\"LaunchLogo\"", in: launching) == 1)

        for scale in [2.0, 3.0] {
            let light = try #require(Self.bundleImage("LaunchLogo", scale: scale, style: .light))
            let dark = try #require(Self.bundleImage("LaunchLogo", scale: scale, style: .dark))
            let lightMap = try #require(Bitmap(light, width: light.width, height: light.height))
            let darkMap = try #require(Bitmap(dark, width: dark.width, height: dark.height))

            #expect(lightMap.pixel(0, 0).alpha == 0, "@\(scale)x 라이트 모서리 \(lightMap.pixel(0, 0))")
            #expect(Self.count(in: lightMap, near: Self.ink) > 0, "@\(scale)x 라이트 먹색 글자")
            #expect(Self.count(in: lightMap, near: Self.dotGreen) > 0, "@\(scale)x 라이트 초록 점")
            #expect(Self.count(in: darkMap, near: Self.inkDark) > 0, "@\(scale)x 다크 흰 글자")
            #expect(Self.count(in: darkMap, near: Self.dotGreen) > 0, "@\(scale)x 다크 초록 점")

            // 대조군: 두 그림이 서로 바뀌지 않았다.
            #expect(Self.count(in: lightMap, near: Self.inkDark) == 0, "@\(scale)x 라이트에 흰 글자")
            #expect(Self.count(in: darkMap, near: Self.ink) == 0, "@\(scale)x 다크에 먹색 글자")
        }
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
        "SEO-200 V6 앱 Swift 소스(ios/Chaekmeokja, 주석 뺌)와 빌드된 앱 Info 사전의 문자열 → \"책먹자\" 0번 / 대조군: 같은 읽기로 SignInView의 \"AppLogo\"와 Info 사전의 \"LaunchLogo\"는 찾음"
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
        let signIn = DSSource.code(try Self.read("Chaekmeokja/Features/SignIn/SignInView.swift"))
        #expect(signIn.contains("\"AppLogo\""))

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

    private static let iconJSON = "Chaekmeokja/Resources/AppIcon.icon/icon.json"

    /// 앱 타깃만 Config/Info.plist를 쓴다. 테스트 타깃 블록과 가른다.
    private static let appTarget = "INFOPLIST_FILE = Config/Info.plist;"

    /// K7 바탕색 #2f6b4f.
    /// 새 아이콘 바탕, 점, 글자 색(SEO-262).
    private static let iconBlack = RGBA(red: 0x11, green: 0x11, blue: 0x11, alpha: 255)
    private static let dotGreen = RGBA(red: 0x4f, green: 0xa4, blue: 0x76, alpha: 255)
    private static let white = RGBA(red: 0xff, green: 0xff, blue: 0xff, alpha: 255)
    /// 시작 화면 글자 색. 앱 먹색(`ink`) 라이트·다크와 같다.
    private static let ink = RGBA(red: 0x17, green: 0x20, blue: 0x1b, alpha: 255)
    private static let inkDark = RGBA(red: 0xec, green: 0xef, blue: 0xea, alpha: 255)

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// 앱 번들의 에셋 카탈로그 그림. 화면이 실제로 그리는 것과 같다.
    private static func bundleImage(
        _ name: String, scale: CGFloat, style: UIUserInterfaceStyle = .light
    ) -> CGImage? {
        let traits = UITraitCollection { traits in
            traits.displayScale = scale
            traits.userInterfaceStyle = style
        }
        return UIImage(named: name, in: .main, compatibleWith: traits)?.cgImage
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

    // MARK: - 픽셀

    struct RGBA: CustomStringConvertible {
        let red: Int
        let green: Int
        let blue: Int
        let alpha: Int

        var description: String { "(\(red), \(green), \(blue), \(alpha))" }
    }

    /// sRGB RGBA 8비트(premultiplied) 픽셀. 첫 줄이 그림의 위쪽이다.
    struct Bitmap {
        let width: Int
        let height: Int
        private let bytes: [UInt8]

        init?(_ image: CGImage, width: Int, height: Int) {
            var bytes = [UInt8](repeating: 0, count: width * height * 4)
            let drawn = bytes.withUnsafeMutableBytes { buffer -> Bool in
                guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                    let context = CGContext(
                        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return false }
                context.interpolationQuality = .high
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { return nil }
            self.width = width
            self.height = height
            self.bytes = bytes
        }

        init(filledWith color: RGBA, width: Int, height: Int) {
            self.width = width
            self.height = height
            let one = [color.red, color.green, color.blue, color.alpha].map { UInt8($0) }
            self.bytes = Array([[UInt8]](repeating: one, count: width * height).joined())
        }

        func pixel(_ x: Int, _ y: Int) -> RGBA {
            let index = (y * width + x) * 4
            return RGBA(
                red: Int(bytes[index]), green: Int(bytes[index + 1]), blue: Int(bytes[index + 2]),
                alpha: Int(bytes[index + 3]))
        }
    }

    /// 불투명하고 채널마다 `color`에서 24 안인 색.
    private static func isNear(_ pixel: RGBA, _ color: RGBA) -> Bool {
        pixel.alpha >= 240
            && abs(pixel.red - color.red) <= 24
            && abs(pixel.green - color.green) <= 24
            && abs(pixel.blue - color.blue) <= 24
    }

    /// `color`에 가까운 픽셀 수.
    private static func count(in bitmap: Bitmap, near color: RGBA) -> Int {
        var count = 0
        for y in 0..<bitmap.height {
            for x in 0..<bitmap.width where isNear(bitmap.pixel(x, y), color) {
                count += 1
            }
        }
        return count
    }
}
