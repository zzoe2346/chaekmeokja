import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct ReviewCompleteTests {
    private static func range(_ start: Int, _ end: Int) -> ReviewRange {
        ReviewSaveFixtures.range(start, end)
    }

    /// 다 소화한 사진 한 장의 세션으로 마치기를 할 수 있는 화면 모델.
    private static func harness(
        sessionId: String = "se_1",
        saveAPI: FakeReviewSaveAPI = FakeReviewSaveAPI(),
        upload: UploadQueueHarness
    ) -> ReviewSaveHarness {
        ReviewSaveHarness(
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(sessionId: sessionId, [ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1)])),
            saveAPI: saveAPI,
            upload: upload,
            sessionId: sessionId
        )
    }

    @Test(
        "REV-12 V58 마지막 사진에서 마치기 → 그 사진 PUT 뒤 POST …/review/complete 1번, 헤더 키가 세션 json의 키. 200 next action → .action, 세션 json의 키 없음 / next summary → .summary"
    )
    func completeSavesThenCompletesWithStoredKey() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        let gate = UploadGate()
        saveAPI.holdComplete(gate)
        saveAPI.scriptComplete(.success(.action))
        let harness = Self.harness(saveAPI: saveAPI, upload: UploadQueueHarness(directory: directory))
        let model = harness.model

        await model.onAppear()
        try #require(model.canComplete)
        try #require(model.nextButtonText == "2개 남기고 마치기" || model.nextButtonText == "마치기")
        model.toggle(Self.range(7, 7))

        // "1개 남기고 마치기"(바꾼 뒤)
        let pressed = Task { await model.next() }
        let reached = await ReviewSaveWaiting.until { saveAPI.completeCalls.count == 1 }
        try #require(reached)

        #expect(saveAPI.events == ["save:ph_1", "complete:se_1"])
        let call = try #require(saveAPI.completeCalls.first)
        #expect(call.sessionId == "se_1")
        let stored = await harness.upload.queue.storedCompleteKey(sessionId: "se_1")
        #expect(stored != nil)
        #expect(call.idempotencyKey == stored)
        #expect(saveAPI.saveCalls.first?.draft.selections == [Self.range(3, 4)])

        gate.open()
        await pressed.value

        #expect(saveAPI.completeCalls.count == 1)
        #expect(harness.routes.routes == [.action(sessionId: "se_1")])
        #expect(await harness.upload.queue.storedCompleteKey(sessionId: "se_1") == nil)

        // next summary → .summary
        let summaryDirectory = UploadQueueDirectory()
        defer { summaryDirectory.tearDown() }
        let summarySave = FakeReviewSaveAPI()
        summarySave.scriptComplete(.success(.summary))
        let summary = Self.harness(saveAPI: summarySave, upload: UploadQueueHarness(directory: summaryDirectory))

        await summary.model.onAppear()
        await summary.model.complete()

        #expect(summarySave.completeCalls.count == 1)
        #expect(summarySave.saveCalls.isEmpty)
        #expect(summary.routes.routes == [.summary(sessionId: "se_1")])
        #expect(await summary.upload.queue.storedCompleteKey(sessionId: "se_1") == nil)
    }

    @Test(
        "REV-12 V59 완료 연결 실패 뒤 ReviewModel을 새로 만들어(앱 다시 열기) 다시 마치기 → 같은 키. 대조군: 200을 받은 뒤 다른 세션 마치기 → 다른 키 / 응답 전 두 번 누름 → 완료 1번"
    )
    func completeKeepsKeyAcrossRelaunch() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let firstSave = FakeReviewSaveAPI()
        firstSave.scriptComplete(.failure(ReviewSaveFixtures.offline))
        let first = Self.harness(saveAPI: firstSave, upload: UploadQueueHarness(directory: directory))

        await first.model.onAppear()
        await first.model.complete()

        #expect(firstSave.completeCalls.count == 1)
        #expect(first.routes.routes.isEmpty)
        #expect(first.model.message == "인터넷에 연결되어 있지 않아요")
        let firstKey = try #require(firstSave.completeCalls.first?.idempotencyKey)

        // 앱 다시 열기: 같은 폴더의 큐, 새 화면 모델
        let secondSave = FakeReviewSaveAPI()
        secondSave.scriptComplete(.success(.action))
        let second = Self.harness(saveAPI: secondSave, upload: first.upload.reopened())

        await second.model.onAppear()
        await second.model.complete()

        #expect(secondSave.completeCalls.map(\.idempotencyKey) == [firstKey])
        #expect(second.routes.routes == [.action(sessionId: "se_1")])

        // 대조군: 200을 받은 뒤 다른 세션 마치기
        let otherSave = FakeReviewSaveAPI()
        let other = Self.harness(sessionId: "se_2", saveAPI: otherSave, upload: second.upload)

        await other.model.onAppear()
        await other.model.complete()

        let otherCall = try #require(otherSave.completeCalls.first)
        #expect(otherSave.completeCalls.count == 1)
        #expect(otherCall.sessionId == "se_2")
        #expect(otherCall.idempotencyKey != firstKey)

        // 대조군: 응답 전 두 번 누름
        let doubleDirectory = UploadQueueDirectory()
        defer { doubleDirectory.tearDown() }
        let doubleSave = FakeReviewSaveAPI()
        let gate = UploadGate()
        doubleSave.holdComplete(gate)
        let double = Self.harness(saveAPI: doubleSave, upload: UploadQueueHarness(directory: doubleDirectory))
        let model = double.model

        await model.onAppear()
        let firstPress = Task { await model.complete() }
        let reached = await ReviewSaveWaiting.until { doubleSave.completeCalls.count == 1 }
        try #require(reached)
        #expect(model.isCompleting == true)
        let secondPress = Task { await model.complete() }
        try await Task.sleep(for: .milliseconds(50))
        gate.open()
        await firstPress.value
        await secondPress.value

        #expect(doubleSave.completeCalls.count == 1)
        #expect(double.routes.routes == [.action(sessionId: "se_1")])
    }

    @Test(
        "REV-12 V61 완료 409 IDEMPOTENCY_IN_PROGRESS → \"잠시 뒤에 다시 해 주세요\", 키 그대로 / 409 REVIEW_NOT_READY → GET …/review 1번 더"
    )
    func completeConflictsKeepKeyOrReload() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        saveAPI.scriptComplete(
            .failure(ReviewSaveFixtures.idempotencyInProgress), .failure(ReviewSaveFixtures.reviewNotReady))
        let harness = Self.harness(saveAPI: saveAPI, upload: UploadQueueHarness(directory: directory))
        let model = harness.model

        await model.onAppear()
        try #require(harness.reviewAPI.callCount == 1)

        // 409 IDEMPOTENCY_IN_PROGRESS
        await model.complete()

        #expect(saveAPI.completeCalls.count == 1)
        #expect(model.message == "잠시 뒤에 다시 해 주세요")
        #expect(harness.routes.routes.isEmpty)
        let key = try #require(saveAPI.completeCalls.first?.idempotencyKey)
        #expect(await harness.upload.queue.storedCompleteKey(sessionId: "se_1") == key)
        #expect(harness.reviewAPI.callCount == 1)

        // 409 REVIEW_NOT_READY
        await model.complete()

        #expect(saveAPI.completeCalls.map(\.idempotencyKey) == [key, key])
        #expect(harness.reviewAPI.callCount == 2)
        #expect(harness.routes.routes.isEmpty)
        #expect(harness.closes.count == 0)
    }

    @Test(
        "REV-12 V73 세션 json이 깨진 JSON → 지워짐, 다음 shotOrder가 서버 photoCount + 1, 마치기 → 새 키로 완료 1번. 대조군: 정상 json → 그 키"
    )
    func brokenSessionFileGetsNewKey() async throws {
        let brokenKey = "0B7D6E3A-1C2F-4A5B-9C8D-7E6F5A4B3C2D"
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let file = upload.queue.sessionFileURL(sessionId: "se_1")
        try FileManager.default.createDirectory(
            at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let broken = Data(#"{"completeKey": "\#(brokenKey)", "nextShotOrder": "#.utf8)
        try broken.write(to: file)

        // S05에 들어올 때 서버 photoCount 4
        #expect(await upload.queue.alignShotOrder(sessionId: "se_1", serverPhotoCount: 4) == 5)
        #expect((try? Data(contentsOf: file)) != broken)

        let saveAPI = FakeReviewSaveAPI()
        let harness = Self.harness(saveAPI: saveAPI, upload: upload)
        await harness.model.onAppear()
        await harness.model.complete()

        #expect(saveAPI.completeCalls.count == 1)
        let newKey = try #require(saveAPI.completeCalls.first?.idempotencyKey)
        #expect(newKey != brokenKey)
        #expect(newKey.lowercased() != brokenKey.lowercased())
        #expect(!newKey.isEmpty)
        #expect(harness.routes.routes == [.action(sessionId: "se_1")])

        // 대조군: 정상 json → 그 키
        let keptKey = "5D4C3B2A-6E7F-4081-92A3-B4C5D6E7F809"
        let keptDirectory = UploadQueueDirectory()
        defer { keptDirectory.tearDown() }
        let keptUpload = UploadQueueHarness(directory: keptDirectory)
        let keptFile = keptUpload.queue.sessionFileURL(sessionId: "se_1")
        try FileManager.default.createDirectory(
            at: keptFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(#"{"completeKey": "\#(keptKey)", "nextShotOrder": 3}"#.utf8).write(to: keptFile)

        let keptSave = FakeReviewSaveAPI()
        let kept = Self.harness(saveAPI: keptSave, upload: keptUpload)
        await kept.model.onAppear()
        await kept.model.complete()

        #expect(keptSave.completeCalls.map(\.idempotencyKey) == [keptKey])
        #expect(kept.routes.routes == [.action(sessionId: "se_1")])
    }
}
