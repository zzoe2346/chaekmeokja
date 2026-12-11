import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기 "마치기" 뒤 고른 울림 저장이 실패하면 실패 캡슐을 한 번 띄운다. 다음 단계는 막지 않는다.
@MainActor
@Suite
struct ReviewLevelSaveFailureTests {
    /// 정한 문장 ID의 저장만 실패시키는 울림 저장 가짜.
    @MainActor
    private final class FailingFeelings {
        private let failing: Set<String>
        private let error: any Error
        private(set) var calls: [String] = []

        init(failing: Set<String>, error: any Error) {
            self.failing = failing
            self.error = error
        }

        func save(_ highlightId: String, _ rating: Int) throws {
            calls.append(highlightId)
            if failing.contains(highlightId) { throw error }
        }
    }

    @MainActor
    private final class NoticeRecorder {
        private(set) var texts: [String] = []

        func show(_ text: String) { texts.append(text) }
    }

    /// 표시 [3,4]에 4, [7,7]에 5를 고르고 마친다. 응답은 [hl_2, hl_3].
    private static func complete(
        feelings: FailingFeelings, notices: NoticeRecorder, routes: ReviewRouteRecorder, directory: UploadQueueDirectory
    ) async throws {
        let saveAPI = FakeReviewFinishAPI()
        saveAPI.scriptFinish(.success(ReviewCompletion(highlightIds: ["hl_2", "hl_3"])))
        let upload = UploadQueueHarness(directory: directory)
        let photosAPI = NoPhotosAPI()
        let fetcher = PhotoRecordingFetcher(.failure(URLError(.badServerResponse)))
        let loaderNow = MySentencesFixtures.now
        let clock = CleanupClock(ReviewFixtures.start)
        let model = ReviewModel(
            sessionId: "se_1",
            reviewAPI: FakeReviewAPI(
                ReviewSaveFixtures.fresh(sessionId: "se_1", [ReviewSaveFixtures.readyPhoto("ph_1", shotOrder: 1)])),
            photosAPI: photosAPI,
            imageLoader: PhotoImageLoader(photosAPI: photosAPI, fetcher: fetcher, now: { loaderNow }),
            uploadQueue: upload.queue,
            now: { clock.now },
            onClose: {},
            sentencesAPI: NoReviewSentencesAPI(),
            config: { nil },
            saveAPI: saveAPI,
            onRoute: { routes.route($0) },
            saveFeeling: { highlightId, rating in try feelings.save(highlightId, rating) },
            showFailureNotice: { notices.show($0) }
        )
        await model.onAppear()
        let ranges = try #require(model.selection(photoId: "ph_1")?.ranges)
        try #require(ranges.map(\.start).sorted() == [3, 7])
        model.setLevel(4, for: ReviewRange(start: 3, end: 4))
        model.setLevel(5, for: ReviewRange(start: 7, end: 7))
        await model.complete()
    }

    @Test(
        "울림 저장 hl_2 실패(서버 500) → 실패 캡슐 1번 \"저장하지 못했어요. 다시 해 주세요\", hl_3도 저장 시도, 경로 .summary. 대조군: 모두 성공 → 캡슐 0번"
    )
    func failedLevelSaveShowsNotice() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let feelings = FailingFeelings(
            failing: ["hl_2"], error: APIError.server(status: 500, code: "INTERNAL", message: "x"))
        let notices = NoticeRecorder()
        let routes = ReviewRouteRecorder()
        try await Self.complete(feelings: feelings, notices: notices, routes: routes, directory: directory)

        #expect(feelings.calls == ["hl_2", "hl_3"])
        #expect(notices.texts == ["저장하지 못했어요. 다시 해 주세요"])
        #expect(routes.routes == [.summary(sessionId: "se_1")])

        // 대조군
        let okDirectory = UploadQueueDirectory()
        defer { okDirectory.tearDown() }
        let okFeelings = FailingFeelings(failing: [], error: APIError.network(.notConnectedToInternet))
        let okNotices = NoticeRecorder()
        let okRoutes = ReviewRouteRecorder()
        try await Self.complete(feelings: okFeelings, notices: okNotices, routes: okRoutes, directory: okDirectory)

        #expect(okFeelings.calls == ["hl_2", "hl_3"])
        #expect(okNotices.texts.isEmpty)
        #expect(okRoutes.routes == [.summary(sessionId: "se_1")])
    }

    @Test("울림 저장 둘 다 연결 없음으로 실패 → 실패 캡슐 1번 \"인터넷에 연결되어 있지 않아요\"")
    func offlineLevelSaveShowsOfflineNoticeOnce() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let feelings = FailingFeelings(
            failing: ["hl_2", "hl_3"], error: APIError.network(.notConnectedToInternet))
        let notices = NoticeRecorder()
        let routes = ReviewRouteRecorder()
        try await Self.complete(feelings: feelings, notices: notices, routes: routes, directory: directory)

        #expect(notices.texts == ["인터넷에 연결되어 있지 않아요"])
        #expect(routes.routes == [.summary(sessionId: "se_1")])
    }
}
