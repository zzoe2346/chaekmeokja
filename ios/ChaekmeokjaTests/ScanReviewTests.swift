import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 스캔에서 연 문장 고르기. 서랍 묶음은 책 없이 고르고 서랍에 넣고, 문장 고르기는 미루지 않는다(✕는 고른 데까지 남긴다).
@MainActor
@Suite
struct ScanReviewTests {
    @MainActor
    final class KeptRecorder {
        private(set) var ids: [String] = []

        func keep(_ id: String) {
            ids.append(id)
        }
    }

    /// 다 읽은 사진 한 장(표시 [3,4]·[7,7])의 세션. 마치기를 할 수 있다.
    @MainActor
    struct Harness {
        let model: ReviewModel
        let saveAPI: FakeReviewSaveAPI
        let closes = ReviewCloseRecorder()
        let routes = ReviewRouteRecorder()
        let kept = KeptRecorder()

        init(
            _ mode: ReviewModel.ScanMode?, upload: UploadQueueHarness, draft: ReviewDraft? = nil,
            saveAPI: FakeReviewSaveAPI = FakeReviewSaveAPI()
        ) {
            let photo = ReviewFixtures.photo(
                "ph_1", shotOrder: 1, status: .ready,
                marked: [ReviewFixtures.marked(3, 4), ReviewFixtures.marked(7, 7)], draft: draft)
            let photosAPI = NoPhotosAPI()
            let loaderNow = MySentencesFixtures.now
            let clock = CleanupClock(ReviewFixtures.start)
            self.saveAPI = saveAPI
            let closes = closes
            let routes = routes
            let kept = kept
            model = ReviewModel(
                sessionId: "se_1",
                reviewAPI: FakeReviewAPI(ReviewSaveFixtures.fresh(sessionId: "se_1", [photo])),
                photosAPI: photosAPI,
                imageLoader: PhotoImageLoader(
                    photosAPI: photosAPI, fetcher: PhotoRecordingFetcher(.failure(URLError(.badServerResponse))),
                    now: { loaderNow }),
                uploadQueue: upload.queue,
                now: { clock.now },
                onClose: { closes.close() },
                saveAPI: saveAPI,
                onRoute: { routes.route($0) },
                scanMode: mode,
                onKeptInDrawer: { kept.keep($0) }
            )
        }
    }

    @Test(
        "서랍 묶음의 마지막 사진 버튼 \"서랍에 넣기\" → 그 사진을 저장하고 마치기 없이 서랍으로(onKeptInDrawer se_1), 결산으로 가지 않는다. 대조군: 책 세션은 마치기 1번 뒤 결산"
    )
    func drawerKeepsWithoutCompleting() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let drawer = Harness(.drawer, upload: UploadQueueHarness(directory: directory))
        await drawer.model.onAppear()
        try #require(drawer.model.canComplete)
        #expect(drawer.model.nextButtonText == "서랍에 넣기")
        drawer.model.toggle(ReviewSaveFixtures.range(7, 7))
        await drawer.model.next()

        #expect(drawer.saveAPI.saveCalls.map(\.photoId) == ["ph_1"])
        #expect(drawer.saveAPI.completeCalls.isEmpty)
        #expect(drawer.kept.ids == ["se_1"])
        #expect(drawer.routes.routes.isEmpty)

        let bookDirectory = UploadQueueDirectory()
        defer { bookDirectory.tearDown() }
        let book = Harness(.book, upload: UploadQueueHarness(directory: bookDirectory))
        await book.model.onAppear()
        #expect(book.model.nextButtonText != "서랍에 넣기")
        await book.model.next()
        #expect(book.saveAPI.completeCalls.map(\.sessionId) == ["se_1"])
        #expect(book.routes.routes == [.summary(sessionId: "se_1")])
        #expect(book.kept.ids.isEmpty)
    }

    @Test(
        "스캔 책 세션에서 ✕ → 닫지 않고 \"고른 문장까지 남기고 닫을까요?\", 남기고 닫기 → 마치기 1번 뒤 결산. 대조군: 독서 세션의 ✕는 묻지 않고 저장 뒤 닫는다"
    )
    func scanCloseAsksThenCompletes() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let scan = Harness(.book, upload: UploadQueueHarness(directory: directory))
        await scan.model.onAppear()
        await scan.model.closeReview()
        #expect(scan.model.showsScanCloseConfirm)
        #expect(scan.closes.count == 0)
        #expect(scan.saveAPI.completeCalls.isEmpty)

        await scan.model.confirmScanClose()
        #expect(!scan.model.showsScanCloseConfirm)
        #expect(scan.saveAPI.completeCalls.map(\.sessionId) == ["se_1"])
        #expect(scan.routes.routes == [.summary(sessionId: "se_1")])

        let readingDirectory = UploadQueueDirectory()
        defer { readingDirectory.tearDown() }
        let reading = Harness(nil, upload: UploadQueueHarness(directory: readingDirectory))
        await reading.model.onAppear()
        await reading.model.closeReview()
        #expect(!reading.model.showsScanCloseConfirm)
        #expect(reading.closes.count == 1)
        #expect(reading.saveAPI.completeCalls.isEmpty)
    }

    @Test(
        "서랍 묶음에서 ✕ → 남기고 닫기 → 지금 사진을 저장하고 서랍으로(onKeptInDrawer se_1). 마치기는 부르지 않는다"
    )
    func drawerCloseKeepsInDrawer() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let drawer = Harness(.drawer, upload: UploadQueueHarness(directory: directory))
        await drawer.model.onAppear()
        drawer.model.toggle(ReviewSaveFixtures.range(7, 7))
        await drawer.model.closeReview()
        #expect(drawer.model.showsScanCloseConfirm)
        #expect(drawer.kept.ids.isEmpty)

        await drawer.model.confirmScanClose()
        #expect(drawer.saveAPI.saveCalls.map(\.photoId) == ["ph_1"])
        #expect(drawer.saveAPI.completeCalls.isEmpty)
        #expect(drawer.kept.ids == ["se_1"])
        #expect(drawer.closes.count == 0)
    }

    @Test(
        "서랍에서 책을 정해 연 묶음, 임시 저장에 고른 문장 [3,4] → 고르기 화면을 그리지 않고(불러오는 중) 마치기 1번 뒤 결산. 대조군: 임시 저장이 없으면(고르기 전에 넣은 묶음) 마치지 않고 고르기 화면에 머문다"
    )
    func chosenDrawerCompletesOnOpen() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let draft = ReviewDraft(
            selections: [ReviewSaveFixtures.range(3, 4)], manualTexts: [], skipped: false,
            updatedAt: ReviewFixtures.start)
        let chosen = Harness(.drawerBookChosen, upload: UploadQueueHarness(directory: directory), draft: draft)
        await chosen.model.onAppear()
        #expect(chosen.saveAPI.completeCalls.map(\.sessionId) == ["se_1"])
        #expect(chosen.routes.routes == [.summary(sessionId: "se_1")])
        #expect(chosen.model.shownLoadState == .loading)

        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let unpicked = Harness(.drawerBookChosen, upload: UploadQueueHarness(directory: emptyDirectory))
        await unpicked.model.onAppear()
        #expect(unpicked.saveAPI.completeCalls.isEmpty)
        #expect(unpicked.routes.routes.isEmpty)
        #expect(unpicked.model.photos.map(\.photoId) == ["ph_1"])
        #expect(unpicked.model.shownLoadState == .loaded)
    }

    @Test(
        "표시를 잃은 책 없는 세션(앱을 다시 켬)의 마치기가 409 SESSION_NO_BOOK → 서랍으로(onKeptInDrawer se_1). 대조군: 500이면 문구를 보이고 머문다"
    )
    func noBookCompleteKeepsInDrawer() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saveAPI = FakeReviewSaveAPI()
        saveAPI.scriptComplete(.failure(.server(status: 409, code: "SESSION_NO_BOOK", message: "")))
        let lost = Harness(nil, upload: UploadQueueHarness(directory: directory), saveAPI: saveAPI)
        await lost.model.onAppear()
        await lost.model.complete()
        #expect(lost.kept.ids == ["se_1"])
        #expect(lost.routes.routes.isEmpty)

        let failedDirectory = UploadQueueDirectory()
        defer { failedDirectory.tearDown() }
        let failedAPI = FakeReviewSaveAPI()
        failedAPI.scriptComplete(.failure(.server(status: 500, code: "INTERNAL", message: "")))
        let failed = Harness(nil, upload: UploadQueueHarness(directory: failedDirectory), saveAPI: failedAPI)
        await failed.model.onAppear()
        await failed.model.complete()
        #expect(failed.kept.ids.isEmpty)
        #expect(failed.model.message != nil)
    }
}
