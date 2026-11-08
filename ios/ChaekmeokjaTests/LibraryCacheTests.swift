import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LibraryCacheTests {
    @Test(
        "LIB-01 V26 GET /library 200 → 캐시 파일이 그 사용자 이름으로 생기고 파일 보호가 completeUntilFirstUserAuthentication. 대조군: 다른 사용자로 로그인 → 앞 사용자 캐시를 읽지 않는다"
    )
    func cachesPerUserWithFileProtection() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryFixtures.full()
        let userA = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(library)),
            directory: directory.url,
            userID: LibraryFixtures.userA
        )

        await userA.model.onAppear()

        let fileURL = userA.cache.fileURL(userID: LibraryFixtures.userA)
        #expect(fileURL.lastPathComponent.contains(LibraryFixtures.userA))
        #expect(fileURL.resolvingSymlinksInPath().path.hasPrefix(directory.url.resolvingSymlinksInPath().path))
        #expect(FileManager.default.fileExists(atPath: fileURL.path))
        let attributes = try FileManager.default.attributesOfItem(atPath: fileURL.path)
        #expect(attributes[.protectionKey] as? FileProtectionType == .completeUntilFirstUserAuthentication)
        #expect(userA.cache.load(userID: LibraryFixtures.userA) == library)

        // 대조군: 같은 기기에서 다른 사용자, 연결 없음
        let userB = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            directory: directory.url,
            userID: LibraryFixtures.userB
        )

        await userB.model.onAppear()

        #expect(userB.cache.load(userID: LibraryFixtures.userB) == nil)
        #expect(userB.model.library == nil)
        #expect(userB.model.phase == .failed)
        #expect(!userB.cache.fileURL(userID: LibraryFixtures.userB).lastPathComponent.contains(LibraryFixtures.userA))
    }
}
