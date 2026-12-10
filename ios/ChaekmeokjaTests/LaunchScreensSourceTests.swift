import Foundation
import Testing

@Suite
struct LaunchScreensSourceTests {
    @Test(
        "IOS-29 V10 Info.plist UILaunchScreen → UIColorName은 LaunchBackground, UIImageName은 LaunchLogo"
    )
    func launchingViewMatchesLaunchScreen() throws {
        // 시작 화면(Info.plist UILaunchScreen)의 색과 그림 이름
        let plistURL = Self.iosRoot.appendingPathComponent("Config/Info.plist")
        // Info.plist는 Xcode 전처리를 거친다: `#if`·`#endif` 같은 전처리 줄을 빼고 읽는다
        let plistText = try String(contentsOf: plistURL, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("#") }
            .joined(separator: "\n")
        let plistData = Data(plistText.utf8)
        let plist = try #require(
            try PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any]
        )
        let launchScreen = try #require(plist["UILaunchScreen"] as? [String: Any])
        #expect(launchScreen["UIColorName"] as? String == "LaunchBackground")
        #expect(launchScreen["UIImageName"] as? String == "LaunchLogo")
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }
}
