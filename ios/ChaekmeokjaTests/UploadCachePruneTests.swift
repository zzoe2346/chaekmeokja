import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
struct UploadCachePruneTests {
    @Test(
        "P-CAP-06 V39 localPhotoCacheDays 30, uploaded 31일 전·29일 전, captured·registered·put 40일 전, uploaded 정확히 30일 전 → 31일 전만 지워짐"
    )
    func prunesUploadedOlderThanDays() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let now = UploadQueueFixtures.now
        let day = UploadCleanupFixtures.day
        let seeder = PhotoSeeder(root: directory.url)
        let old = try await seeder.uploaded(at: now.addingTimeInterval(-31 * day))
        let recent = try await seeder.uploaded(at: now.addingTimeInterval(-29 * day))
        let exact = try await seeder.uploaded(at: now.addingTimeInterval(-30 * day))
        let captured = try await seeder.captured(at: now.addingTimeInterval(-40 * day))
        let registered = try await seeder.registered(at: now.addingTimeInterval(-40 * day))
        let put = try await seeder.put(at: now.addingTimeInterval(-40 * day))

        // 앞으로 옴: 지금 시각의 큐
        let queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadCleanupFixtures.userA,
            api: FakePhotoUploadAPI(),
            uploader: FakeBackgroundUploader(uploading: [registered.key, put.key]),
            now: { now }
        )
        let before = Dictionary(uniqueKeysWithValues: await queue.items().map { ($0.key, $0) })
        try #require(before[old.key]?.uploadedAt == now.addingTimeInterval(-31 * day))
        try #require(before[exact.key]?.uploadedAt == now.addingTimeInterval(-30 * day))
        try #require(before[registered.key]?.state == .registered)

        await queue.pruneCache(maxAgeDays: 30, maxMegabytes: 500)

        #expect(!UploadCleanupFixtures.exists(seeder.directory(old.key)))
        for kept in [recent, exact, captured, registered, put] {
            #expect(UploadCleanupFixtures.hasPhoto(in: seeder.directory(kept.key)))
        }
        let keys = Set(await queue.items().map(\.key))
        #expect(keys == [recent.key, exact.key, captured.key, registered.key, put.key])
    }

    @Test("P-CAP-06 V40 localPhotoCacheMB 1, uploaded 600KB 두 장(오래된 것 A) → A만 지워짐. 대조군: 500KB 두 장 → 둘 다 남음")
    func prunesOldestUploadedOverMegabytes() async throws {
        let now = UploadQueueFixtures.now
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let seeder = PhotoSeeder(root: directory.url)
        let photoA = try await seeder.uploaded(
            at: now.addingTimeInterval(-2 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 600))
        let photoB = try await seeder.uploaded(
            at: now.addingTimeInterval(-1 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 600))
        let queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadCleanupFixtures.userA,
            api: FakePhotoUploadAPI(),
            uploader: FakeBackgroundUploader(),
            now: { now }
        )

        await queue.pruneCache(maxAgeDays: 30, maxMegabytes: 1)

        #expect(!UploadCleanupFixtures.exists(seeder.directory(photoA.key)))
        #expect(UploadCleanupFixtures.hasPhoto(in: seeder.directory(photoB.key)))
        #expect(Set(await queue.items().map(\.key)) == [photoB.key])

        // 대조군: 500KB 두 장
        let controlDirectory = UploadQueueDirectory()
        defer { controlDirectory.tearDown() }
        let controlSeeder = PhotoSeeder(root: controlDirectory.url)
        let smallA = try await controlSeeder.uploaded(
            at: now.addingTimeInterval(-2 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 500))
        let smallB = try await controlSeeder.uploaded(
            at: now.addingTimeInterval(-1 * 3_600), jpeg: UploadCleanupFixtures.jpeg(kilobytes: 500))
        let controlQueue = UploadQueue(
            rootDirectory: controlDirectory.url,
            userId: UploadCleanupFixtures.userA,
            api: FakePhotoUploadAPI(),
            uploader: FakeBackgroundUploader(),
            now: { now }
        )

        await controlQueue.pruneCache(maxAgeDays: 30, maxMegabytes: 1)

        #expect(UploadCleanupFixtures.hasPhoto(in: controlSeeder.directory(smallA.key)))
        #expect(UploadCleanupFixtures.hasPhoto(in: controlSeeder.directory(smallB.key)))
        #expect(Set(await controlQueue.items().map(\.key)) == [smallA.key, smallB.key])
    }
}
