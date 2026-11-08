import Foundation
import Testing

@Suite
struct AppBundleTests {
    @Test("IOS-01 V1 앱 최소 iOS는 26.0이다")
    func minimumOSVersion() throws {
        let value = try #require(Bundle.main.object(forInfoDictionaryKey: "MinimumOSVersion") as? String)
        #expect(value == "26.0")
    }

    @Test("IOS-01 V6 앱 번들 ID는 com.chaekmeokja.app, 보이는 이름은 책먹자다")
    func bundleIdentifierAndDisplayName() throws {
        let identifier = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleIdentifier") as? String)
        let displayName = try #require(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
        #expect(identifier == "com.chaekmeokja.app")
        #expect(displayName == "책먹자")
    }
}
