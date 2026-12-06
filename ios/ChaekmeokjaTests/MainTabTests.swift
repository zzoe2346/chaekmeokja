import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MainTabTests {
    @Test("IOS-18 V18 .main → 탭 5개, 순서 홈, 서재, 문장, 해보기, 기록, 처음 고른 탭 홈")
    func mainHasFiveTabsStartingAtHome() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchHarness(defaults: storage.defaults)

        await harness.model.start()
        try #require(harness.model.state == .main)

        #expect(MainTab.allCases == [.home, .library, .highlights, .actions, .stats])
        #expect(MainTab.allCases.map(\.title) == ["홈", "서재", "문장", "해보기", "기록"])
        #expect(harness.model.selectedTab == .home)
    }
}
