import APIClient
import DesignSystem
import Testing

@Suite
struct PackageLinkTests {
    @Test("IOS-01 V2 앱이 DesignSystem 패키지를 링크한다")
    func linksDesignSystem() {
        #expect(DesignSystem.moduleName == "DesignSystem")
    }

    @Test("IOS-01 V3 앱이 APIClient 패키지를 링크한다")
    func linksAPIClient() {
        #expect(APIClient.moduleName == "APIClient")
    }
}
