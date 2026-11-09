import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReadingEntryTests {
    @Test(
        "SES-03 V15 들어올 때 GET /sessions status reviewing → .review / done이고 큐 비어 있음 → .summary / done이고 이 세션 큐에 1장 → .review / open → S05"
    )
    func entryRoutesByStatus() async throws {
        // reviewing
        let reviewingDirectory = UploadQueueDirectory()
        defer { reviewingDirectory.tearDown() }
        let reviewing = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(session: [.success(ReadingFixtures.session(status: .reviewing))]),
            upload: UploadQueueHarness(directory: reviewingDirectory)
        )
        await reviewing.model.onAppear()

        #expect(reviewing.sessionAPI.sessionCalls == ["se_1"])
        #expect(reviewing.exits.routes == [.review(sessionId: "se_1")])

        // done, 큐 비어 있음
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let doneEmpty = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(session: [.success(ReadingFixtures.session(status: .done))]),
            upload: UploadQueueHarness(directory: emptyDirectory)
        )
        await doneEmpty.model.onAppear()

        #expect(doneEmpty.exits.routes == [.summary(sessionId: "se_1")])

        // done, 이 세션 큐에 1장
        let queuedDirectory = UploadQueueDirectory()
        defer { queuedDirectory.tearDown() }
        let doneQueued = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(session: [.success(ReadingFixtures.session(status: .done))]),
            upload: UploadQueueHarness(directory: queuedDirectory)
        )
        try await doneQueued.enqueuePhoto()
        await doneQueued.model.onAppear()

        #expect(doneQueued.exits.routes == [.review(sessionId: "se_1")])

        // done, 다른 세션 큐에만 1장 → 이 세션 큐는 비어 있다
        let otherDirectory = UploadQueueDirectory()
        defer { otherDirectory.tearDown() }
        let doneOther = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(session: [.success(ReadingFixtures.session(status: .done))]),
            upload: UploadQueueHarness(directory: otherDirectory)
        )
        try await doneOther.enqueuePhoto(sessionId: "se_other")
        await doneOther.model.onAppear()

        #expect(doneOther.exits.routes == [.summary(sessionId: "se_1")])

        // open → S05를 그린다
        let openDirectory = UploadQueueDirectory()
        defer { openDirectory.tearDown() }
        let open = ReadingHarness(
            sessionAPI: FakeSessionReadingAPI(session: [.success(ReadingFixtures.session(status: .open))]),
            upload: UploadQueueHarness(directory: openDirectory)
        )
        await open.model.onAppear()

        #expect(open.exits.routes.isEmpty)
        #expect(open.exits.notFoundCount == 0)
        #expect(open.model.session?.status == .open)
        #expect(open.bookDetailAPI.calls == ["bk_1"])
        #expect(open.model.bookTitle == "아주 작은 습관의 힘")
    }

    @Test(
        "SES-03 V18 S05 화면 → 들어오기·앞으로 옴·사진 추가로는 나가지 않고, 나가는 동작은 독서 끝뿐(닫기·뒤로 버튼이 없는 모양은 App-only)"
    )
    func onlyEndReadingLeaves() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let sessionAPI = FakeSessionReadingAPI(
            session: [.success(ReadingFixtures.session(status: .open))],
            end: [.success(ReadingFixtures.session(status: .done))]
        )
        let harness = ReadingHarness(sessionAPI: sessionAPI, upload: UploadQueueHarness(directory: directory))

        await harness.model.onAppear()
        await harness.model.sceneBecameActive()
        try await harness.enqueuePhoto()
        await harness.model.photoAdded()

        #expect(harness.exits.routes.isEmpty)
        #expect(harness.exits.notFoundCount == 0)
        #expect(harness.sessionAPI.endCalls.isEmpty)

        await harness.model.endReading()

        #expect(harness.sessionAPI.endCalls.count == 1)
        #expect(harness.exits.routes == [.review(sessionId: "se_1")])
    }
}
