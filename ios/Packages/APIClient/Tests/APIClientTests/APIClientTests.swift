import APIClient
import Testing

@Suite
struct APIClientTests {
    @Test("IOS-01 V5 APIClient 패키지 테스트가 앱 테스트 계획에서 돈다")
    func moduleName() {
        #expect(APIClient.moduleName == "APIClient")
    }
}
