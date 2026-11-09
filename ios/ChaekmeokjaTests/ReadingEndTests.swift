import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReadingEndTests {
    /// 열린 세션으로 들어온 S05. 끝내기 응답은 `end`.
    private static func openReading(
        end: Result<ReadingSession, APIError>, clock: CleanupClock, directory: UploadQueueDirectory
    ) async -> ReadingHarness {
        let harness = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(
                session: [.success(ReadingFixtures.session(status: .open))],
                end: [end]
            ),
            clock: clock,
            upload: UploadQueueHarness(directory: directory)
        )
        await harness.model.onAppear()
        return harness
    }

    @Test(
        "SES-03 V16 독서 끝을 시계 10:00:00에 누름 → POST …/end endedAt 10:00:00Z. 응답 reviewing → .review / done, 큐 빔 → .summary / done, 이 세션 큐 1장 → .review"
    )
    func endReadingSendsEndedAtAndRoutes() async throws {
        // 응답 reviewing
        let reviewingDirectory = UploadQueueDirectory()
        defer { reviewingDirectory.tearDown() }
        let reviewing = await Self.openReading(
            end: .success(ReadingFixtures.session(status: .reviewing)),
            clock: CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z")),
            directory: reviewingDirectory
        )

        await reviewing.model.endReading()

        #expect(
            reviewing.sessionAPI.endCalls == [
                .init(id: "se_1", endedAt: ReadingFixtures.date("2026-11-09T10:00:00Z"))
            ])
        #expect(reviewing.exits.routes == [.review(sessionId: "se_1")])

        // 응답 done, 큐 빔
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let doneEmpty = await Self.openReading(
            end: .success(ReadingFixtures.session(status: .done)),
            clock: CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z")),
            directory: emptyDirectory
        )

        await doneEmpty.model.endReading()

        #expect(doneEmpty.sessionAPI.endCalls.count == 1)
        #expect(doneEmpty.exits.routes == [.summary(sessionId: "se_1")])

        // 응답 done, 이 세션 큐 1장
        let queuedDirectory = UploadQueueDirectory()
        defer { queuedDirectory.tearDown() }
        let doneQueued = await Self.openReading(
            end: .success(ReadingFixtures.session(status: .done)),
            clock: CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z")),
            directory: queuedDirectory
        )
        try await doneQueued.enqueuePhoto()

        await doneQueued.model.endReading()

        #expect(doneQueued.sessionAPI.endCalls.count == 1)
        #expect(doneQueued.exits.routes == [.review(sessionId: "se_1")])
    }

    @Test(
        "SES-03 V17 10:00에 누른 독서 끝이 연결 실패, 10:05에 다시 해 보기 → 두 번째 endedAt도 10:00. 대조군: 응답 전 두 번 누름 → POST …/end 1번"
    )
    func retryKeepsFirstEndedAt() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let clock = CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z"))
        let harness = await Self.openReading(
            end: .failure(ReadingFixtures.offline), clock: clock, directory: directory)
        harness.sessionAPI.scriptEnd(.success(ReadingFixtures.session(status: .done)))

        await harness.model.endReading()

        #expect(harness.sessionAPI.endCalls.count == 1)
        #expect(harness.model.message == "인터넷에 연결되어 있지 않아요")
        #expect(harness.exits.routes.isEmpty)
        #expect(harness.model.isEnding == false)

        // 10:05에 다시 해 보기
        clock.set(ReadingFixtures.date("2026-11-09T10:05:00Z"))
        await harness.model.endReading()

        #expect(
            harness.sessionAPI.endCalls.map(\.endedAt) == [
                ReadingFixtures.date("2026-11-09T10:00:00Z"),
                ReadingFixtures.date("2026-11-09T10:00:00Z"),
            ])
        #expect(harness.exits.routes == [.summary(sessionId: "se_1")])

        // 대조군: 응답 전 두 번 누름
        let heldDirectory = UploadQueueDirectory()
        defer { heldDirectory.tearDown() }
        let held = await Self.openReading(
            end: .success(ReadingFixtures.session(status: .done)),
            clock: CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z")),
            directory: heldDirectory
        )
        let gate = UploadGate()
        held.sessionAPI.holdEnd(gate)

        let first = Task { await held.model.endReading() }
        await BookPickerWaiting.until { held.sessionAPI.endCalls.count == 1 }
        #expect(held.model.isEnding)
        await held.model.endReading()
        gate.open()
        await first.value

        #expect(held.sessionAPI.endCalls.count == 1)
        #expect(held.exits.routes == [.summary(sessionId: "se_1")])
    }

    @Test("SES-03 V74 독서 끝 404 → 세션 화면 닫기(onNotFound 1번), 다른 화면으로 가지 않음")
    func notFoundClosesSession() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = await Self.openReading(
            end: .failure(ReadingFixtures.notFound),
            clock: CleanupClock(ReadingFixtures.date("2026-11-09T10:00:00Z")),
            directory: directory
        )

        await harness.model.endReading()

        #expect(harness.sessionAPI.endCalls.count == 1)
        #expect(harness.exits.notFoundCount == 1)
        #expect(harness.exits.routes.isEmpty)
    }
}
