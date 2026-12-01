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

    /// 아이콘 그림(Done when 3에서 AppLogo가 곧 아이콘 그림)에서 흰 글자가 차지하는 가로 폭을 1024 기준으로 잰다.
    @Test(
        "SEO-200 V3 아이콘 그림(AppLogo) 가운데 띠 → 흰 글자 가로 폭이 1024 기준 820±12 / 대조군: 같은 크기 #2f6b4f 단색 그림에서는 흰 글자가 없음"
    )
    func glyphWidthIs820Of1024() throws {
        let logo = try #require(Self.bundleImage("AppLogo", scale: 3))
        let bitmap = try #require(Bitmap(logo, width: logo.width, height: logo.height))
        let span = try #require(Self.whiteSpan(in: bitmap), "흰 글자를 찾지 못했다")
        let width = Double(span.upperBound - span.lowerBound + 1) / Double(bitmap.width) * 1024
        #expect(abs(width - 820) <= 12, "글자 폭 \(width)")

        // 대조군: 흰 글자가 없는 그림은 잴 것이 없다.
        let solid = Bitmap(filledWith: Self.k7Green, width: bitmap.width, height: bitmap.height)
        #expect(Self.whiteSpan(in: solid) == nil)
    }

    // MARK: - Done when 3: 시작·로그인 로고

    @Test(
        "SEO-200 V4 로그인 로고(AppLogo)와 시작 화면 로고(LaunchLogo @2x·@3x) → 64px로 맞추면 서로 같은 그림, 초록(#2f6b4f 계열) 바탕에 흰 글자 / 대조군: #2f6b4f 단색 그림은 다른 그림으로 걸림"
    )
    func launchAndSignInLogosAreTheIcon() throws {
        // 화면이 부르는 이름: 로그인은 AppLogo, 시작 화면은 LaunchLogo.
        let signIn = DSSource.code(try Self.read("Chaekmeokja/Features/SignIn/SignInView.swift"))
        #expect(DSSource.count(of: "Image(\"AppLogo\")", in: signIn) == 1)
        let launching = DSSource.code(try Self.read("Chaekmeokja/Features/Launch/LaunchingView.swift"))
        #expect(DSSource.count(of: "\"LaunchLogo\"", in: launching) == 1)

        let appLogo = try #require(Self.bundleImage("AppLogo", scale: 3))
        let launch2x = try #require(Self.bundleImage("LaunchLogo", scale: 2))
        let launch3x = try #require(Self.bundleImage("LaunchLogo", scale: 3))

        let side = 64
        let app = try #require(Bitmap(appLogo, width: side, height: side))
        let small = try #require(Bitmap(launch2x, width: side, height: side))
        let large = try #require(Bitmap(launch3x, width: side, height: side))
        #expect(Self.differingFraction(app, small) <= 0.02, "AppLogo ≠ LaunchLogo@2x")
        #expect(Self.differingFraction(app, large) <= 0.02, "AppLogo ≠ LaunchLogo@3x")

        // 아이콘 그림인지: 글자 위아래는 초록 바탕, 가운데 띠에는 흰 글자.
        let full = try #require(Bitmap(appLogo, width: appLogo.width, height: appLogo.height))
        for (fx, fy) in [(0.5, 0.15), (0.5, 0.85)] {
            let pixel = full.pixel(Int(Double(full.width) * fx), Int(Double(full.height) * fy))
            #expect(Self.isK7Green(pixel), "(\(fx), \(fy))의 색 \(pixel)")
        }
        #expect(Self.whiteFraction(in: full) >= 0.03, "흰 글자 비율 \(Self.whiteFraction(in: full))")

        // 대조군: 비교가 다른 그림을 가려낸다.
        let solid = Bitmap(filledWith: Self.k7Green, width: side, height: side)
        #expect(Self.differingFraction(app, solid) > 0.02)
        #expect(Self.whiteFraction(in: Bitmap(filledWith: Self.k7Green, width: side, height: side)) == 0)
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
    private static let k7Green = RGBA(red: 0x2f, green: 0x6b, blue: 0x4f, alpha: 255)

    private static func read(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// 앱 번들의 에셋 카탈로그 그림. 화면이 실제로 그리는 것과 같다.
    private static func bundleImage(_ name: String, scale: CGFloat) -> CGImage? {
        UIImage(named: name, in: .main, compatibleWith: UITraitCollection(displayScale: scale))?.cgImage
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

    /// 두 그림(같은 크기)에서 어느 채널이든 48 넘게 다른 픽셀의 비율.
    private static func differingFraction(_ lhs: Bitmap, _ rhs: Bitmap) -> Double {
        guard lhs.width == rhs.width, lhs.height == rhs.height else { return 1 }
        var differing = 0
        for y in 0..<lhs.height {
            for x in 0..<lhs.width {
                let left = lhs.pixel(x, y)
                let right = rhs.pixel(x, y)
                let diff = max(
                    abs(left.red - right.red), abs(left.green - right.green), abs(left.blue - right.blue),
                    abs(left.alpha - right.alpha))
                if diff > 48 {
                    differing += 1
                }
            }
        }
        return Double(differing) / Double(lhs.width * lhs.height)
    }

    /// 불투명하고 #2f6b4f에서 채널마다 72 안, 초록이 가장 센 색.
    private static func isK7Green(_ pixel: RGBA) -> Bool {
        pixel.alpha >= 240
            && abs(pixel.red - k7Green.red) <= 72
            && abs(pixel.green - k7Green.green) <= 72
            && abs(pixel.blue - k7Green.blue) <= 72
            && pixel.green > pixel.red && pixel.green > pixel.blue
    }

    private static func isWhite(_ pixel: RGBA, threshold: Int) -> Bool {
        pixel.alpha >= 240 && pixel.red >= threshold && pixel.green >= threshold && pixel.blue >= threshold
    }

    /// 가운데 띠(세로 30~70%)에서 거의 흰(235 이상) 픽셀의 비율.
    private static func whiteFraction(in bitmap: Bitmap) -> Double {
        let rows = Int(Double(bitmap.height) * 0.3)..<Int(Double(bitmap.height) * 0.7)
        var white = 0
        for y in rows {
            for x in 0..<bitmap.width where isWhite(bitmap.pixel(x, y), threshold: 235) {
                white += 1
            }
        }
        return Double(white) / Double(max(rows.count * bitmap.width, 1))
    }

    /// 가운데 띠(세로 25~75%, 가장자리 2% 뺌)에서 흰(200 이상) 픽셀이 있는 가장 왼쪽·오른쪽 열.
    private static func whiteSpan(in bitmap: Bitmap) -> ClosedRange<Int>? {
        let rows = Int(Double(bitmap.height) * 0.25)..<Int(Double(bitmap.height) * 0.75)
        let columns = Int(Double(bitmap.width) * 0.02)..<Int(Double(bitmap.width) * 0.98)
        var left: Int?
        var right: Int?
        for x in columns {
            for y in rows where isWhite(bitmap.pixel(x, y), threshold: 200) {
                left = min(left ?? x, x)
                right = max(right ?? x, x)
                break
            }
        }
        guard let left, let right else { return nil }
        return left...right
    }
}
