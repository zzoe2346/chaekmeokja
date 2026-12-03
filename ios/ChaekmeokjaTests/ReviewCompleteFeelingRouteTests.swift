import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기 "마치기" 뒤 갈 곳(SEO-275): 남긴 문장이 있으면 해보기 제안 전에 울림 장, 없으면 지금처럼.
@MainActor
@Suite
struct ReviewCompleteFeelingRouteTests {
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
        "SEO-275 V1 문장 2개 남기고 마치기, 응답 highlightIds [hl_2, hl_3]·next action → 마치기 요청 1번, 울림 장 .feeling(se_1, [hl_2, hl_3], action). 대조군: highlightIds [] → 울림 장 없이 .action"
    )
    func sentencesRouteToFeelingSteps() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = await Self.completed(
            .success(ReviewCompletion(next: .action, highlightIds: ["hl_2", "hl_3"])), directory: directory)

        #expect(harness.saveAPI.finishCalls.count == 1)
        #expect(harness.saveAPI.finishCalls.first?.sessionId == "se_1")
        #expect(harness.saveAPI.finishCalls.first?.idempotencyKey.isEmpty == false)
        #expect(harness.routes.routes == [.feeling(sessionId: "se_1", highlightIds: ["hl_2", "hl_3"], next: .action)])

        // 대조군: 남긴 문장이 0개면 해보기 제안으로 바로.
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = await Self.completed(
            .success(ReviewCompletion(next: .action, highlightIds: [])), directory: emptyDirectory)

        #expect(empty.saveAPI.finishCalls.count == 1)
        #expect(empty.routes.routes == [.action(sessionId: "se_1")])
    }

    @Test(
        "SEO-275 V2 응답 highlightIds [hl_2]·next summary → .feeling(se_1, [hl_2], summary). 대조군: highlightIds []·next summary → .summary, 마치기 실패(연결 없음) → 경로 없음"
    )
    func summaryNextIsCarriedThroughFeelingSteps() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = await Self.completed(
            .success(ReviewCompletion(next: .summary, highlightIds: ["hl_2"])), directory: directory)

        #expect(harness.routes.routes == [.feeling(sessionId: "se_1", highlightIds: ["hl_2"], next: .summary)])

        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = await Self.completed(
            .success(ReviewCompletion(next: .summary, highlightIds: [])), directory: emptyDirectory)

        #expect(empty.routes.routes == [.summary(sessionId: "se_1")])

        let failedDirectory = UploadQueueDirectory()
        defer { failedDirectory.tearDown() }
        let failed = await Self.completed(.failure(ReviewSaveFixtures.offline), directory: failedDirectory)

        #expect(failed.saveAPI.finishCalls.count == 1)
        #expect(failed.routes.routes.isEmpty)
        #expect(failed.model.message == "인터넷에 연결되어 있지 않아요")
    }
}
