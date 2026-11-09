import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct SessionShotOrderTests {
    /// `Photos/<userId>/sessions/se_1.json`.
    private static func sessionFile(_ directory: UploadQueueDirectory) -> URL {
        directory.userDirectory()
            .appendingPathComponent("sessions", isDirectory: true)
            .appendingPathComponent("se_1.json")
    }

    private static func writeSessionFile(_ directory: UploadQueueDirectory, nextShotOrder: Int) throws {
        let file = sessionFile(directory)
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"nextShotOrder": \#(nextShotOrder)}"#.utf8).write(to: file)
    }

    /// 세션 json `nextShotOrder` 3을 둔 큐로 S05에 들어온다. 서버 `photoCount`는 `serverPhotoCount`.
    private static func enterReading(serverPhotoCount: Int, directory: UploadQueueDirectory) async throws
        -> ReadingHarness
    {
        try writeSessionFile(directory, nextShotOrder: 3)
        let harness = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(
                session: [.success(ReadingFixtures.session(status: .open, photoCount: serverPhotoCount))]
            ),
            upload: UploadQueueHarness(directory: directory)
        )
        await harness.model.onAppear()
        return harness
    }

    @Test("CAP-05 V38 세션 json nextShotOrder 3, S05에 들어올 때 서버 photoCount 5 → 다음 사진 shotOrder 6 / photoCount 1 → 3")
    func entryAlignsNextShotOrder() async throws {
        // 서버 photoCount 5
        let behindDirectory = UploadQueueDirectory()
        defer { behindDirectory.tearDown() }
        let behind = try await Self.enterReading(serverPhotoCount: 5, directory: behindDirectory)
        let behindQueue = try #require(behind.upload?.queue)

        #expect(behind.sessionAPI.sessionCalls == ["se_1"])
        #expect(await behindQueue.takeShotOrder(sessionId: "se_1") == 6)

        // 서버 photoCount 1
        let aheadDirectory = UploadQueueDirectory()
        defer { aheadDirectory.tearDown() }
        let ahead = try await Self.enterReading(serverPhotoCount: 1, directory: aheadDirectory)
        let aheadQueue = try #require(ahead.upload?.queue)

        #expect(await aheadQueue.takeShotOrder(sessionId: "se_1") == 3)
    }
}
