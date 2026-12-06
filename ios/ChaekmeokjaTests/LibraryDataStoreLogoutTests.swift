import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 로그아웃하거나 다른 사용자가 들어오면 서재 파일과 `DataStore`의 서재 줄에 앞 사용자 문장이 없는지(SEO-173).
/// (위험: 데이터노출)
@Suite
@MainActor
struct LibraryDataStoreLogoutTests {
    @Test(
        "SEO-173 사용자 A가 서재를 받음(파일·DataStore 서재 줄 있음) → 로그아웃(logout()) → 파일 없음, hasLibrary false, libraryBook·libraryHighlight·libraryTodayHighlight nil. 대조군: 로그아웃 전에는 있음"
    )
    func logoutClearsLibraryFileAndStore() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let app = harness.model
        let store = app.dataStore
        let library = LibraryStoreFixtures.model(
            store: store, libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), cache: app.libraryCache,
            defaults: harness.storage, isSignedIn: { [app] in app.state == .main })
        await library.onAppear()
        let fileURL = app.libraryCache.fileURL(userID: LibraryFixtures.userA)

        // 대조군: 로그아웃 전에는 있다.
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        #expect(store.hasLibrary)
        #expect(store.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")

        let result = await app.logout()

        #expect(result == .done)
        #expect(app.state == .signIn)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
        #expect(app.libraryCache.load(userID: LibraryFixtures.userA) == nil)
        #expect(!app.dataStore.hasLibrary)
        #expect(app.dataStore.libraryBook(id: "bk_1") == nil)
        #expect(app.dataStore.libraryHighlight(id: "hl_9") == nil)
        #expect(app.dataStore.libraryHighlight(id: "hl_8") == nil)
        #expect(app.dataStore.libraryTodayHighlight(id: "hl_9") == nil)
    }

    @Test(
        "SEO-173 사용자 A가 서재를 받음 → AuthEvent.loggedOut → 파일 없음, hasLibrary false, libraryHighlight nil. 대조군: loggedOut 전에는 있음"
    )
    func loggedOutEventClearsLibraryFileAndStore() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let app = harness.model
        let store = app.dataStore
        let library = LibraryStoreFixtures.model(
            store: store, libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())), cache: app.libraryCache,
            defaults: harness.storage, isSignedIn: { [app] in app.state == .main })
        await library.onAppear()
        let fileURL = app.libraryCache.fileURL(userID: LibraryFixtures.userA)

        // 대조군
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        #expect(store.hasLibrary)

        harness.tokenStore.clear()
        app.handle(.loggedOut)

        #expect(app.state == .signIn)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
        #expect(!app.dataStore.hasLibrary)
        #expect(app.dataStore.libraryBook(id: "bk_1") == nil)
        #expect(app.dataStore.libraryHighlight(id: "hl_9") == nil)
        #expect(app.dataStore.libraryTodayHighlight(id: "hl_9") == nil)
    }

    @Test(
        "SEO-173 사용자 A가 서재를 받음 → 로그아웃 정리 없이 사용자 B가 들어옴(GET /me B) → A 파일 없음, hasLibrary false, 줄 nil, B의 서재가 연결 실패면 불러오지 못함(A 문장 없음). 대조군: B가 들어오기 전에는 A 파일·줄 있음"
    )
    func otherUserSignInClearsPreviousUserLibrary() async throws {
        let harness = LibraryUserSwitchHarness()
        defer { harness.tearDown() }
        let app = harness.model
        await app.start()
        try #require(app.state == .main)
        let libraryA = LibraryStoreFixtures.model(
            store: app.dataStore, libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            cache: app.libraryCache, defaults: harness.storage, userID: LibraryFixtures.userA,
            isSignedIn: { [app] in app.state == .main })
        await libraryA.onAppear()
        let fileA = app.libraryCache.fileURL(userID: LibraryFixtures.userA)

        // 대조군: B가 들어오기 전.
        #expect(FileManager.default.fileExists(atPath: fileA.path))
        #expect(app.dataStore.hasLibrary)
        #expect(app.dataStore.libraryHighlight(id: "hl_9") != nil)

        await app.start()
        try #require(app.state == .main)

        #expect(!FileManager.default.fileExists(atPath: fileA.path))
        #expect(app.libraryCache.load(userID: LibraryFixtures.userA) == nil)
        #expect(!app.dataStore.hasLibrary)
        #expect(app.dataStore.libraryBook(id: "bk_1") == nil)
        #expect(app.dataStore.libraryHighlight(id: "hl_9") == nil)
        #expect(app.dataStore.libraryHighlight(id: "hl_8") == nil)
        #expect(app.dataStore.libraryTodayHighlight(id: "hl_9") == nil)

        let libraryB = LibraryStoreFixtures.model(
            store: app.dataStore, libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            cache: app.libraryCache, defaults: harness.storage, userID: LibraryFixtures.userB,
            isSignedIn: { [app] in app.state == .main })
        await libraryB.onAppear()

        #expect(libraryB.phase == .failed)
        #expect(libraryB.recentHighlights.isEmpty)
        #expect(libraryB.readingBooks.isEmpty)
        #expect(!app.dataStore.hasLibrary)
    }

    @Test(
        "SEO-173 GET /library가 도는 사이 로그아웃 → 늦게 온 A의 서재 응답 → 파일 없음, hasLibrary false, libraryHighlight nil. 대조군: 로그아웃 없이 응답이 오면 파일·줄 있음",
        .timeLimit(.minutes(1))
    )
    func lateLibraryResponseAfterLogoutIsDropped() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let app = harness.model
        let libraryAPI = HeldLibraryAPI(.success(LibraryFixtures.full()))
        let library = LibraryStoreFixtures.model(
            store: app.dataStore, libraryAPI: libraryAPI, cache: app.libraryCache, defaults: harness.storage,
            isSignedIn: { [app] in app.state == .main })
        let fileURL = app.libraryCache.fileURL(userID: LibraryFixtures.userA)

        let appear = Task { await library.onAppear() }
        await libraryAPI.arrival()
        let result = await app.logout()
        try #require(result == .done)
        libraryAPI.release()
        await appear.value

        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
        #expect(!app.dataStore.hasLibrary)
        #expect(app.dataStore.libraryHighlight(id: "hl_9") == nil)
        #expect(app.dataStore.libraryBook(id: "bk_1") == nil)

        // 대조군: 로그아웃 없이 응답이 옴
        let other = DataStoreAppHarness()
        defer { other.tearDown() }
        await other.model.start()
        try #require(other.model.state == .main)
        let otherApp = other.model
        let otherAPI = HeldLibraryAPI(.success(LibraryFixtures.full()))
        let otherLibrary = LibraryStoreFixtures.model(
            store: otherApp.dataStore, libraryAPI: otherAPI, cache: otherApp.libraryCache, defaults: other.storage,
            isSignedIn: { [otherApp] in otherApp.state == .main })

        let otherAppear = Task { await otherLibrary.onAppear() }
        await otherAPI.arrival()
        otherAPI.release()
        await otherAppear.value

        let otherFile = otherApp.libraryCache.fileURL(userID: LibraryFixtures.userA)
        #expect(FileManager.default.fileExists(atPath: otherFile.path))
        #expect(otherApp.dataStore.hasLibrary)
        #expect(otherApp.dataStore.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
    }
}
