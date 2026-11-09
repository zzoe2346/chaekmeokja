import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct UploadSignOutTests {
    @Test(
        "CAP-05 V42 사용자 A의 큐 captured 1장·uploaded 1장에서 AuthEvent.loggedOut → captured 남음, uploaded 지워짐. 사용자 B로 로그인 → 큐 0장, A 폴더 그대로, 등록 0번. 다시 A로 로그인 → 등록 1번"
    )
    func loggedOutKeepsPendingForSameUser() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let seeder = PhotoSeeder(root: directory.url, userId: UploadCleanupFixtures.userA, start: Date())
        let uploaded = try await seeder.uploaded(at: Date())
        let captured = try await seeder.captured(at: Date())
        let uploadedFolder = seeder.directory(uploaded.key)
        let capturedFolder = seeder.directory(captured.key)
        let harness = UploadSignOutHarness(
            root: directory.url,
            meAPI: FakeMeAPI(
                .success(UploadCleanupFixtures.me(UploadCleanupFixtures.userA)),
                .success(UploadCleanupFixtures.me(UploadCleanupFixtures.userB)),
                .success(UploadCleanupFixtures.me(UploadCleanupFixtures.userA))
            ),
            defaults: storage.defaults
        )
        // A가 로그인해 있는 동안 등록은 연결 실패
        harness.photoAPI.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        await harness.model.start()
        try #require(harness.model.state == .main)
        try #require(await UploadCleanupWaiting.until { harness.photoAPI.registerCalls.count == 1 })

        harness.model.handle(.loggedOut)

        #expect(await UploadCleanupWaiting.until { !UploadCleanupFixtures.exists(uploadedFolder) })
        #expect(UploadCleanupFixtures.hasPhoto(in: capturedFolder))
        #expect(UploadQueueFixtures.stateOnDisk(in: capturedFolder) == "captured")

        // 사용자 B로 로그인
        try await harness.signInAgain()
        try #require(harness.model.state == .main)
        let queueB = try #require(harness.model.uploadQueue)
        await queueB.trigger()

        #expect(await queueB.items().isEmpty)
        #expect(await queueB.pendingCount() == 0)
        #expect(harness.photoAPI.registerCalls.count == 1)
        #expect(UploadCleanupFixtures.hasPhoto(in: capturedFolder))
        #expect(UploadQueueFixtures.stateOnDisk(in: capturedFolder) == "captured")

        // 다시 A로 로그인
        harness.model.handle(.loggedOut)
        harness.photoAPI.failRegister(key: captured.key, with: nil)
        try await harness.signInAgain()
        try #require(harness.model.state == .main)

        #expect(await UploadCleanupWaiting.until { harness.photoAPI.registerCalls.count == 2 })
        #expect(harness.photoAPI.registerCalls.map(\.idempotencyKey) == [captured.key, captured.key])
    }

    @Test("CAP-05 V43 사용자가 한 로그아웃(큐 빔) → A 폴더 없음")
    func userLogoutDeletesUserFolder() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let seeder = PhotoSeeder(root: directory.url, userId: UploadCleanupFixtures.userA, start: Date())
        _ = try await seeder.uploaded(at: Date())
        let harness = UploadSignOutHarness(
            root: directory.url,
            meAPI: FakeMeAPI(.success(UploadCleanupFixtures.me(UploadCleanupFixtures.userA))),
            defaults: storage.defaults
        )
        await harness.model.start()
        try #require(harness.model.state == .main)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 0)
        let userFolder = directory.userDirectory(UploadCleanupFixtures.userA)
        try #require(UploadCleanupFixtures.exists(userFolder))

        await harness.model.logout()

        #expect(harness.model.state == .signIn)
        #expect(await UploadCleanupWaiting.until { !UploadCleanupFixtures.exists(userFolder) })
    }

    @Test(
        "P-CAP-06 V39 localPhotoCacheDays 30, uploaded 31일 전·29일 전, captured·registered·put 40일 전 → 앞으로 옴 뒤 31일 전만 지워짐"
    )
    func foregroundPrunesByDays() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let now = Date()
        let day = UploadCleanupFixtures.day
        let seeder = PhotoSeeder(root: directory.url, userId: UploadCleanupFixtures.userA, start: now)
        let old = try await seeder.uploaded(at: now.addingTimeInterval(-31 * day))
        let recent = try await seeder.uploaded(at: now.addingTimeInterval(-29 * day))
        let captured = try await seeder.captured(at: now.addingTimeInterval(-40 * day))
        let registered = try await seeder.registered(at: now.addingTimeInterval(-40 * day))
        let put = try await seeder.put(at: now.addingTimeInterval(-40 * day))
        let harness = UploadSignOutHarness(
            root: directory.url,
            meAPI: FakeMeAPI(.success(UploadCleanupFixtures.me(UploadCleanupFixtures.userA))),
            config: UploadCleanupFixtures.config(localPhotoCacheDays: 30, localPhotoCacheMB: 500),
            uploader: FakeBackgroundUploader(uploading: [put.key]),
            defaults: storage.defaults
        )
        harness.photoAPI.failRegister(key: captured.key, with: UploadQueueFixtures.offline)
        await harness.model.start()
        try #require(harness.model.state == .main)

        harness.model.triggerUploads()

        #expect(await UploadCleanupWaiting.until { !UploadCleanupFixtures.exists(seeder.directory(old.key)) })
        for kept in [recent, captured, registered, put] {
            #expect(UploadCleanupFixtures.hasPhoto(in: seeder.directory(kept.key)))
        }
    }

    @Test("P-CAP-06 V40 localPhotoCacheMB 1, uploaded 600KB 두 장(오래된 것 A) → 앞으로 옴 뒤 A만 지워짐")
    func foregroundPrunesByMegabytes() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let now = Date()
        let seeder = PhotoSeeder(root: directory.url, userId: UploadCleanupFixtures.userA, start: now)
        let photoA = try await seeder.uploaded(
            at: now.addingTimeInterval(-2 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 600))
        let photoB = try await seeder.uploaded(
            at: now.addingTimeInterval(-1 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 600))
        let harness = UploadSignOutHarness(
            root: directory.url,
            meAPI: FakeMeAPI(.success(UploadCleanupFixtures.me(UploadCleanupFixtures.userA))),
            config: UploadCleanupFixtures.config(localPhotoCacheDays: 30, localPhotoCacheMB: 1),
            defaults: storage.defaults
        )
        await harness.model.start()
        try #require(harness.model.state == .main)

        harness.model.triggerUploads()

        #expect(await UploadCleanupWaiting.until { !UploadCleanupFixtures.exists(seeder.directory(photoA.key)) })
        #expect(UploadCleanupFixtures.hasPhoto(in: seeder.directory(photoB.key)))
    }
}
