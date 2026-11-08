import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MainTabTests {
    @Test("IOS-18 V18 .main → 탭 3개, 순서 서재, 문장, 해보기, 처음 고른 탭 서재")
    func mainHasThreeTabsStartingAtLibrary() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(defaults: storage.defaults)

        await harness.model.start()
        try #require(harness.model.state == .main)

        #expect(MainTab.allCases == [.library, .highlights, .actions])
        #expect(MainTab.allCases.map(\.title) == ["서재", "문장", "해보기"])
        #expect(harness.model.selectedTab == .library)
    }
}
