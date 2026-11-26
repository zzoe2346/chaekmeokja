import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LoggedOutCleanupTests {
    @Test(
        "AUTH-02 V15 .main에서 AuthEvent.loggedOut → .signIn, 서재 캐시 파일 없음, 둔 agreements 없음. 대조군: .signIn에서 같은 이벤트 → .signIn 그대로"
    )
    func loggedOutClearsLibraryCacheAndAgreements() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = SignedInLibraryHarness(defaults: storage.defaults, directory: directory.url)
        await harness.model.start()
        try #require(harness.model.state == .main)
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            cache: harness.cache,
            userID: LibraryFixtures.userA,
            store: harness.model.dataStore
        )
        await library.onAppear()
        let fileURL = harness.cache.fileURL(userID: LibraryFixtures.userA)
        try #require(FileManager.default.fileExists(atPath: fileURL.path))
        try #require(harness.configStore.loadConfirmedAgreements() != nil)

        harness.model.handle(.loggedOut)

        #expect(harness.model.state == .signIn)
        #expect(!FileManager.default.fileExists(atPath: fileURL.path))
        #expect(harness.cache.load(userID: LibraryFixtures.userA) == nil)
        #expect(harness.configStore.loadConfirmedAgreements() == nil)

        // 대조군: 이미 S01
        let signedOutStorage = TestDefaults()
        defer { signedOutStorage.tearDown() }
        let signedOutDirectory = TestDirectory()
        defer { signedOutDirectory.tearDown() }
        let signedOut = SignedInLibraryHarness(
            tokens: nil,
            defaults: signedOutStorage.defaults,
            directory: signedOutDirectory.url
        )
        await signedOut.model.start()
        try #require(signedOut.model.state == .signIn)

        signedOut.model.handle(.loggedOut)

        #expect(signedOut.model.state == .signIn)
    }
}
