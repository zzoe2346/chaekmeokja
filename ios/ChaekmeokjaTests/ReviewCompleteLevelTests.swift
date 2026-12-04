import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기 "마치기" 뒤 갈 곳과 고른 울림 저장. 울림 장은 빠졌다. 울림은 고른 문장 아래 단계 버튼으로 남기고,
/// 마치기 응답의 문장 ID에 저장한 뒤 해보기 제안(또는 독서 끝)으로 바로 간다.
@MainActor
@Suite
struct ReviewCompleteLevelTests {
    /// 마치기 응답을 정하고 `complete()`까지 부른 화면 모델.
    private static func completed(
        _ result: Result<ReviewCompletion, APIError>, directory: UploadQueueDirectory
    ) async -> ReviewFinishHarness {
        let saveAPI = FakeReviewFinishAPI()
        saveAPI.scriptFinish(result)
        let harness = ReviewFinishHarness(saveAPI: saveAPI, upload: UploadQueueHarness(directory: directory))
        await harness.model.onAppear()
        await harness.model.complete()
        return harness
    }

    @Test(
        "마치기 응답 highlightIds [hl_2, hl_3]·next action → 마치기 요청 1번, 울림 장 없이 .action. 울림을 안 골랐으면 저장 0번. 대조군: highlightIds [] → .action"
    )
    func sentencesRouteStraightToAction() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = await Self.completed(
            .success(ReviewCompletion(next: .action, highlightIds: ["hl_2", "hl_3"])), directory: directory)

        #expect(harness.saveAPI.finishCalls.count == 1)
        #expect(harness.saveAPI.finishCalls.first?.sessionId == "se_1")
        #expect(harness.saveAPI.finishCalls.first?.idempotencyKey.isEmpty == false)
        #expect(harness.routes.routes == [.action(sessionId: "se_1")])
        #expect(harness.feelings.calls.isEmpty)

        // 대조군: 남긴 문장이 0개여도 같은 곳.
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = await Self.completed(
            .success(ReviewCompletion(next: .action, highlightIds: [])), directory: emptyDirectory)

        #expect(empty.saveAPI.finishCalls.count == 1)
        #expect(empty.routes.routes == [.action(sessionId: "se_1")])
    }

    @Test(
        "응답 next summary → .summary. 대조군: 마치기 실패(연결 없음) → 경로 없음, 저장 0번"
    )
    func summaryNextGoesToSummary() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = await Self.completed(
            .success(ReviewCompletion(next: .summary, highlightIds: ["hl_2"])), directory: directory)

        #expect(harness.routes.routes == [.summary(sessionId: "se_1")])

        let failedDirectory = UploadQueueDirectory()
        defer { failedDirectory.tearDown() }
        let failed = await Self.completed(.failure(ReviewSaveFixtures.offline), directory: failedDirectory)

        #expect(failed.saveAPI.finishCalls.count == 1)
        #expect(failed.routes.routes.isEmpty)
        #expect(failed.feelings.calls.isEmpty)
        #expect(failed.model.message == "인터넷에 연결되어 있지 않아요")
    }

    @Test(
        "고른 줄 [3,4]에 4, [7,7]에 5를 고르고 마치기, 응답 [hl_2, hl_3] → 저장 (hl_2, 4)·(hl_3, 5) 순서대로, 그 뒤 .action. 대조군: 응답 문장 수가 줄 수와 다르면([hl_2]) 저장 0번, 경로는 그대로"
    )
    func chosenLevelsAreSavedInServerOrder() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = try await Self.leveled(
            .success(ReviewCompletion(next: .action, highlightIds: ["hl_2", "hl_3"])), directory: directory)

        #expect(
            harness.feelings.calls == [
                .init(highlightId: "hl_2", rating: 4), .init(highlightId: "hl_3", rating: 5),
            ])
        #expect(harness.routes.routes == [.action(sessionId: "se_1")])

        // 대조군
        let otherDirectory = UploadQueueDirectory()
        defer { otherDirectory.tearDown() }
        let mismatch = try await Self.leveled(
            .success(ReviewCompletion(next: .action, highlightIds: ["hl_2"])), directory: otherDirectory)

        #expect(mismatch.feelings.calls.isEmpty)
        #expect(mismatch.routes.routes == [.action(sessionId: "se_1")])
    }

    @Test("같은 단계를 다시 누르면 지운다 → level nil, 마치기 뒤 그 줄은 저장 0번. 대조군: 다른 단계를 누르면 바뀜(3 → 2)")
    func sameLevelAgainClears() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewFinishAPI()
        saveAPI.scriptFinish(.success(ReviewCompletion(next: .action, highlightIds: ["hl_2", "hl_3"])))
        let harness = ReviewFinishHarness(saveAPI: saveAPI, upload: UploadQueueHarness(directory: directory))
        await harness.model.onAppear()
        let first = ReviewRange(start: 3, end: 4)
        let second = ReviewRange(start: 7, end: 7)

        harness.model.setLevel(3, for: first)
        harness.model.setLevel(3, for: first)
        #expect(harness.model.level(for: first) == nil)

        // 대조군
        harness.model.setLevel(3, for: second)
        harness.model.setLevel(2, for: second)
        #expect(harness.model.level(for: second) == 2)

        await harness.model.complete()

        #expect(harness.feelings.calls == [.init(highlightId: "hl_3", rating: 2)])
    }

    /// 표시 [3,4]에 4, [7,7]에 5를 고른 뒤 마친 화면 모델.
    private static func leveled(
        _ result: Result<ReviewCompletion, APIError>, directory: UploadQueueDirectory
    ) async throws -> ReviewFinishHarness {
        let saveAPI = FakeReviewFinishAPI()
        saveAPI.scriptFinish(result)
        let harness = ReviewFinishHarness(saveAPI: saveAPI, upload: UploadQueueHarness(directory: directory))
        await harness.model.onAppear()
        let ranges = try #require(harness.model.selection(photoId: "ph_1")?.ranges)
        try #require(ranges.map(\.start).sorted() == [3, 7])
        harness.model.setLevel(4, for: ReviewRange(start: 3, end: 4))
        harness.model.setLevel(5, for: ReviewRange(start: 7, end: 7))
        await harness.model.complete()
        return harness
    }
}
