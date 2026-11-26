import Foundation
import Testing

@testable import Chaekmeokja

/// 처음 서재에서 사용자 가이드가 한 번 저절로 뜨는 것(IOS-31).
/// 값은 서재 화면 모델과 기기 저장(`UserDefaults`)으로 본다. `.standard`에는 쓰지 않는다.
@Suite
@MainActor
struct GuideFirstTimeTests {
    // MARK: - V1 처음 한 번

    @Test(
        """
        IOS-31 V1 빈 UserDefaults에서 onAppear() → isGuidePresented true, guideOpensFirstTime true, hasSeenGuide true \
        / 같은 UserDefaults로 새 LibraryModel의 onAppear() → isGuidePresented false
        """
    )
    func firstAppearPresentsGuideOnce() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        #expect(GuideStore(defaults: storage.defaults).hasSeenGuide == false)

        let first = GuideLibrary(defaults: storage.defaults, directory: directory.url)
        await first.model.onAppear()

        #expect(first.model.isGuidePresented == true)
        #expect(first.model.guideOpensFirstTime == true)
        #expect(GuideStore(defaults: storage.defaults).hasSeenGuide == true)

        // 새 서재 모델, 같은 UserDefaults
        let second = GuideLibrary(defaults: storage.defaults, directory: directory.url)
        await second.model.onAppear()

        #expect(second.model.isGuidePresented == false)
        #expect(second.model.guideOpensFirstTime == false)
    }

    // MARK: - V2 로그아웃과 새 설치

    @Test(
        """
        IOS-31 V2 AppModel.logout() 뒤 같은 UserDefaults → hasSeenGuide true. \
        대조군: 다른 빈 UserDefaults(새 설치) → 새 모델 onAppear()에서 isGuidePresented true
        """
    )
    func guideMarkSurvivesLogout() async throws {
        let logout = SettingsLogoutHarness()
        defer { logout.tearDown() }
        let defaults = logout.storage.defaults
        await logout.model.start()
        try #require(logout.model.state == .main)
        try #require(logout.configStore.loadUserID() == LibraryFixtures.userA)

        // 같은 기기(같은 UserDefaults)에서 처음 서재가 보인다.
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = GuideLibrary(defaults: defaults, directory: directory.url)
        await library.model.onAppear()
        try #require(library.model.isGuidePresented == true)
        try #require(GuideStore(defaults: defaults).hasSeenGuide == true)

        #expect(await logout.model.logout() == .done)
        #expect(logout.model.state == .signIn)
        // 같은 UserDefaults에서 로그아웃이 지우는 값은 지워졌다.
        #expect(logout.configStore.loadUserID() == nil)

        #expect(GuideStore(defaults: defaults).hasSeenGuide == true)
        let after = GuideLibrary(defaults: defaults, directory: directory.url)
        await after.model.onAppear()
        #expect(after.model.isGuidePresented == false)

        // 다른 계정으로 들어와도 같은 기기면 뜨지 않는다.
        let otherAccount = GuideLibrary(
            defaults: defaults, directory: directory.url, userID: LibraryFixtures.userB)
        await otherAccount.model.onAppear()
        #expect(otherAccount.model.isGuidePresented == false)

        // 새 설치: 다른 빈 UserDefaults
        let fresh = TestDefaults()
        defer { fresh.tearDown() }
        let freshDirectory = TestDirectory()
        defer { freshDirectory.tearDown() }
        #expect(GuideStore(defaults: fresh.defaults).hasSeenGuide == false)
        let installed = GuideLibrary(defaults: fresh.defaults, directory: freshDirectory.url)
        await installed.model.onAppear()

        #expect(installed.model.isGuidePresented == true)
    }

    // MARK: - V3 덮개

    @Test(
        """
        IOS-31 V3 isCovered true일 때 onAppear() → isGuidePresented false, hasSeenGuide false \
        / isCovered false로 바꾸고 presentGuideIfFirstTime() → isGuidePresented true, guideOpensFirstTime true, hasSeenGuide true. \
        대조군: 표시가 이미 켜진 UserDefaults에서 덮개가 걷힘 → isGuidePresented false
        """
    )
    func coveredLibraryWaitsForGuide() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let cover = GuideCoverFlag(isCovered: true)
        let library = GuideLibrary(defaults: storage.defaults, directory: directory.url, cover: cover)

        await library.model.onAppear()

        #expect(library.model.isGuidePresented == false)
        #expect(GuideStore(defaults: storage.defaults).hasSeenGuide == false)

        // 덮개가 걷힌다.
        cover.isCovered = false
        library.model.presentGuideIfFirstTime()

        #expect(library.model.isGuidePresented == true)
        #expect(library.model.guideOpensFirstTime == true)
        #expect(GuideStore(defaults: storage.defaults).hasSeenGuide == true)

        // 대조군: 표시가 이미 켜진 기기에서 덮개가 걷힘
        let seen = TestDefaults()
        defer { seen.tearDown() }
        GuideStore(defaults: seen.defaults).markSeen()
        let seenDirectory = TestDirectory()
        defer { seenDirectory.tearDown() }
        let seenCover = GuideCoverFlag(isCovered: true)
        let seenLibrary = GuideLibrary(defaults: seen.defaults, directory: seenDirectory.url, cover: seenCover)

        await seenLibrary.model.onAppear()
        seenCover.isCovered = false
        seenLibrary.model.presentGuideIfFirstTime()

        #expect(seenLibrary.model.isGuidePresented == false)
        #expect(GuideStore(defaults: seen.defaults).hasSeenGuide == true)
    }

    // MARK: - V4 닫으면 ? 버튼이 튐

    @Test(
        """
        IOS-31 V4 처음 뜬 가이드를 닫음(isGuidePresented = false, guideDidDismiss()) → guideHintCount 1, guideOpensFirstTime false. \
        대조군: 표시가 켜진 UserDefaults에서 openGuide() 뒤 닫음 → guideOpensFirstTime false였고 guideHintCount 0
        """
    )
    func dismissingFirstGuideBouncesButton() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = GuideLibrary(defaults: storage.defaults, directory: directory.url)
        await library.model.onAppear()
        try #require(library.model.isGuidePresented == true)
        try #require(library.model.guideOpensFirstTime == true)
        #expect(library.model.guideHintCount == 0)

        library.model.isGuidePresented = false
        library.model.guideDidDismiss()

        #expect(library.model.guideHintCount == 1)
        #expect(library.model.guideOpensFirstTime == false)

        // 대조군: 표시가 켜진 기기에서 ? 버튼으로 연 가이드를 닫음
        let seen = TestDefaults()
        defer { seen.tearDown() }
        GuideStore(defaults: seen.defaults).markSeen()
        let seenDirectory = TestDirectory()
        defer { seenDirectory.tearDown() }
        let reopened = GuideLibrary(defaults: seen.defaults, directory: seenDirectory.url)
        await reopened.model.onAppear()
        try #require(reopened.model.isGuidePresented == false)

        reopened.model.openGuide()
        #expect(reopened.model.isGuidePresented == true)
        #expect(reopened.model.guideOpensFirstTime == false)

        reopened.model.isGuidePresented = false
        reopened.model.guideDidDismiss()

        #expect(reopened.model.guideHintCount == 0)
        #expect(reopened.model.guideOpensFirstTime == false)
    }
}

// MARK: - 도우미

/// 서재를 덮는 화면이 있는지. 테스트가 바꾼다.
@MainActor
private final class GuideCoverFlag {
    var isCovered: Bool

    init(isCovered: Bool) {
        self.isCovered = isCovered
    }
}

/// 가이드 표시를 `defaults`에 두는 서재 모델(S03) 하나. `GET /library`는 빈 서재를 준다.
@MainActor
private struct GuideLibrary {
    let model: LibraryModel

    init(
        defaults: UserDefaults,
        directory: URL,
        userID: String = LibraryFixtures.userA,
        cover: GuideCoverFlag? = nil
    ) {
        let cover = cover ?? GuideCoverFlag(isCovered: false)
        self.model = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty())),
            cache: LibraryCache(directory: directory),
            userID: userID,
            isCovered: { cover.isCovered },
            guideStore: GuideStore(defaults: defaults),
            store: DataStore()
        )
    }
}
