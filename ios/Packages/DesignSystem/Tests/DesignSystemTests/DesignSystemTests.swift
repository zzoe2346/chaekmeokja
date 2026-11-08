import DesignSystem
import Testing

@Suite
struct DesignSystemTests {
    @Test("IOS-01 V4 DesignSystem 패키지 테스트가 앱 테스트 계획에서 돈다")
    func moduleName() {
        #expect(DesignSystem.moduleName == "DesignSystem")
    }
}
