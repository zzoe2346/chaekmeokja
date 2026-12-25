import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
struct ScanDrawerTests {
    // MARK: 스캔

    @Test("카메라가 열리면 넣을 곳은 서랍, 제목 \"서랍에 넣기\". 띠는 최근 책 앞 3권(4권 중)")
    func opensWithDrawerAndRecentBooks() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        #expect(harness.model.target == .drawer)
        #expect(harness.model.targetTitle == "서랍에 넣기")
        await harness.model.loadStrip()
        #expect(harness.model.stripBooks.map(\.id) == ["bk_1", "bk_2", "bk_3"])
    }

    @Test("서랍인 채로 2장 찍고 완료 → 책 없는 세션 하나에 2장을 넣고 끝낸 뒤 onDrawerFinished(문장 고르기로). 대조군: 한 장도 없이 닫으면 세션 없이 닫는다")
    func doneWithDrawerGoesToSelection() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        await harness.model.finishTask?.value

        #expect(harness.drawerAPI.startCount == 1)
        #expect(harness.drawerAPI.scanStarts.isEmpty)
        #expect(await harness.queue.pendingCount(sessionId: "ses_drawer") == 2)
        #expect(harness.sessionAPI.endCalls.map(\.id) == ["ses_drawer"])
        #expect(harness.drawerFinished == ["ses_drawer"])
        #expect(harness.finished.isEmpty)

        let empty = ScanHarness()
        defer { empty.tearDown() }
        empty.model.captureClosed()
        #expect(empty.cancelCount == 1)
        #expect(empty.model.finishTask == nil)
        #expect(empty.drawerAPI.startCount == 0)
    }

    @Test("1장 찍고 띠에서 bk_2를 고르고 1장 더 → 제목 \"책 bk_2에 넣기\", 완료 → bk_2 스캔 세션에 2장, onFinished. 서랍 묶음은 만들지 않는다")
    func pickedStripBookFinishesToReview() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        await harness.model.loadStrip()
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.select(.book(id: "bk_2"))
        harness.model.add(ScanDrawerFixtures.photo())
        #expect(harness.model.targetTitle == "책 bk_2에 넣기")
        harness.model.captureClosed()
        await harness.model.finishTask?.value

        #expect(harness.drawerAPI.scanStarts == ["bk_2"])
        #expect(harness.drawerAPI.startCount == 0)
        #expect(await harness.queue.pendingCount(sessionId: "ses_scan") == 2)
        #expect(harness.sessionAPI.endCalls.map(\.id) == ["ses_scan"])
        #expect(harness.finished == ["ses_scan"])
        #expect(harness.drawerFinished.isEmpty)
    }

    @Test("책을 골랐다가 서랍으로 되돌리면 완료 때 서랍 묶음에 넣는다. 고른 칸을 다시 눌러도 그대로")
    func switchingBackToDrawer() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.select(.book(id: "bk_1"))
        harness.model.select(.drawer)
        harness.model.select(.drawer)
        #expect(harness.model.target == .drawer)
        harness.model.captureClosed()
        await harness.model.finishTask?.value
        #expect(harness.drawerAPI.scanStarts.isEmpty)
        #expect(harness.drawerFinished == ["ses_drawer"])
    }

    @Test("[다른 책] → 시트, bk_9를 누르면 세션 없이 시트가 닫히고 bk_9가 띠 앞에 들어가 골라진다. 대조군: 고르지 않고 닫으면 그대로")
    func otherBookPicksIntoStrip() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        await harness.model.loadStrip()
        harness.model.openOtherBook()
        #expect(harness.model.isOtherBookPresented)
        let picker = harness.model.otherBookPicker
        #expect(picker?.onDefer == nil)
        await picker?.start(bookId: "bk_9")
        #expect(!harness.model.isOtherBookPresented)
        await harness.model.otherBookDidDismiss()

        #expect(harness.drawerAPI.scanStarts.isEmpty)
        #expect(harness.model.target == .book(id: "bk_9"))
        #expect(harness.model.stripBooks.map(\.id) == ["bk_9", "bk_1", "bk_2"])
        #expect(harness.model.targetTitle == "책 bk_9에 넣기")

        harness.model.openOtherBook()
        harness.model.isOtherBookPresented = false
        await harness.model.otherBookDidDismiss()
        #expect(harness.model.target == .book(id: "bk_9"))
        #expect(harness.model.stripBooks.map(\.id) == ["bk_9", "bk_1", "bk_2"])
    }

    @Test("[다른 책]에서 띠에 이미 있는 bk_3을 고르면 자리를 바꾸지 않고 고르기만 한다")
    func otherBookAlreadyInStrip() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        await harness.model.loadStrip()
        harness.model.openOtherBook()
        await harness.model.otherBookPicker?.start(bookId: "bk_3")
        await harness.model.otherBookDidDismiss()
        #expect(harness.model.stripBooks.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        #expect(harness.model.target == .book(id: "bk_3"))
    }

    @Test("서랍 묶음 만들기가 실패하면 문구를 보이고 사진을 지니고 있다. 다시 하면 묶음 하나만 만든다")
    func drawerStartFailureKeepsPhotos() async {
        let drawerAPI = FakeDrawerAPI(startResult: .failure(.server(status: 500, code: "INTERNAL", message: "")))
        let harness = ScanHarness(drawerAPI: drawerAPI)
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        await harness.model.finishTask?.value

        #expect(harness.model.message != nil)
        #expect(harness.model.photoCount == 1)
        #expect(harness.drawerFinished.isEmpty)
    }

    // MARK: 서랍

    private func drawer(
        _ api: FakeDrawerAPI, cancelAPI: FakeSessionCancelAPI = FakeSessionCancelAPI(.success(())),
        waitForRegistration: @escaping @MainActor (String) async -> Void = { _ in }
    ) -> (DrawerModel, ReviewRecorder) {
        let reviews = ReviewRecorder()
        let model = DrawerModel(
            api: api,
            cancelAPI: cancelAPI,
            makeBookPicker: { startAPI, onStarted in
                BookPickerModel(
                    store: DataStore(booksAPI: FakeBookListAPI()), sessionStartAPI: startAPI, finishedBookCount: 0,
                    onStarted: onStarted)
            },
            openReview: { reviews.ids.append($0) },
            waitForRegistration: waitForRegistration
        )
        return (model, reviews)
    }

    @Test("서랍 묶음 2개(3장, 1장) → 쌓인 종이는 4쪽. 빈 서랍은 0")
    func pileCountsPages() async {
        let (model, _) = drawer(
            FakeDrawerAPI(items: [ScanDrawerFixtures.item("s1", photos: 3), ScanDrawerFixtures.item("s2", photos: 1)]))
        await model.load()
        #expect(model.items.map(\.sessionId) == ["s1", "s2"])
        #expect(model.pageCount == 4)

        let (empty, _) = drawer(FakeDrawerAPI())
        await empty.load()
        #expect(empty.items.isEmpty)
        #expect(empty.pageCount == 0)
    }

    @Test("묶음 s1에 책 bk_7 고르기 → PATCH(s1, bk_7), s1이 목록에서 빠지고 서랍이 다 닫힌 뒤 s1 되짚어 보기. s2는 남는다")
    func pickingBookOpensReviewAfterDismiss() async throws {
        let api = FakeDrawerAPI(items: [
            ScanDrawerFixtures.item("s1", photos: 2), ScanDrawerFixtures.item("s2", photos: 1),
        ])
        let (model, reviews) = drawer(api)
        // open()은 목록을 따로 받는다. 테스트는 받기를 직접 기다린다.
        model.isPresented = true
        await model.load()
        let first = try #require(model.items.first)
        model.pickBook(for: first)
        await model.bookPicker?.start(bookId: "bk_7")

        #expect(api.setBookCalls == [.init(sessionId: "s1", bookId: "bk_7")])
        #expect(model.items.map(\.sessionId) == ["s2"])
        #expect(!model.isBookPickerPresented)
        #expect(reviews.ids.isEmpty)

        model.bookPickerDidDismiss()
        #expect(!model.isPresented)
        model.didDismiss()
        #expect(reviews.ids == ["s1"])
    }

    @Test("책 고르기 없이 서랍을 닫으면 되짚어 보기를 열지 않는다")
    func closingWithoutPickOpensNothing() async {
        let (model, reviews) = drawer(FakeDrawerAPI(items: [ScanDrawerFixtures.item("s1", photos: 2)]))
        model.open()
        model.isPresented = false
        model.didDismiss()
        #expect(reviews.ids.isEmpty)
    }

    @Test("묶음 s1 버리기 → cancel(s1)과 목록에서 빠짐. 대조군: 실패하면 문구, s1이 남는다")
    func discardRemovesItem() async throws {
        let cancelAPI = FakeSessionCancelAPI(.success(()))
        let (model, _) = drawer(FakeDrawerAPI(items: [ScanDrawerFixtures.item("s1", photos: 2)]), cancelAPI: cancelAPI)
        await model.load()
        await model.discard(try #require(model.items.first))
        #expect(cancelAPI.calls == ["s1"])
        #expect(model.items.isEmpty)
        #expect(model.message == nil)

        let failing = FakeSessionCancelAPI(.failure(.server(status: 500, code: "INTERNAL", message: "")))
        let (failed, _) = drawer(FakeDrawerAPI(items: [ScanDrawerFixtures.item("s1", photos: 2)]), cancelAPI: failing)
        await failed.load()
        await failed.discard(try #require(failed.items.first))
        #expect(failed.items.map(\.sessionId) == ["s1"])
        #expect(failed.message != nil)
    }

    @Test("버리기를 눌러 알림창이 먼저 닫히고 버릴 묶음이 비어도 → cancel(s1), s1이 빠지고 s2는 남는다. 대조군: 취소하면 cancel 없이 둘 다 남는다")
    func discardAfterAlertClosed() async throws {
        let items = [ScanDrawerFixtures.item("s1", photos: 2), ScanDrawerFixtures.item("s2", photos: 1)]
        let cancelAPI = FakeSessionCancelAPI(.success(()))
        let (model, _) = drawer(FakeDrawerAPI(items: items), cancelAPI: cancelAPI)
        await model.load()
        model.askDiscard(try #require(model.items.first))
        let asked = try #require(model.discardTarget)
        // 시스템은 버튼을 누르면 알림창을 닫으며 값을 비운다. 버튼의 Task는 그 뒤에 돈다.
        model.discardTarget = nil
        await model.discard(asked)
        #expect(cancelAPI.calls == ["s1"])
        #expect(model.items.map(\.sessionId) == ["s2"])
        #expect(model.pageCount == 1)

        let untouched = FakeSessionCancelAPI(.success(()))
        let (kept, _) = drawer(FakeDrawerAPI(items: items), cancelAPI: untouched)
        await kept.load()
        kept.askDiscard(try #require(kept.items.first))
        kept.discardTarget = nil
        #expect(untouched.calls.isEmpty)
        #expect(kept.items.map(\.sessionId) == ["s1", "s2"])
    }

    @Test("가운데 묶음 s2(1장) 버리기가 500으로 실패 → s1, s2, s3 차례와 6쪽 그대로, 문구. 대조군: 404면 이미 없으니 s2가 빠지고 5쪽, 문구 없음")
    func failedDiscardRestoresPlace() async {
        let items = [
            ScanDrawerFixtures.item("s1", photos: 3), ScanDrawerFixtures.item("s2", photos: 1),
            ScanDrawerFixtures.item("s3", photos: 2),
        ]
        let failing = FakeSessionCancelAPI(.failure(.server(status: 500, code: "INTERNAL", message: "")))
        let (failed, _) = drawer(FakeDrawerAPI(items: items), cancelAPI: failing)
        await failed.load()
        await failed.discard(items[1])
        #expect(failed.items.map(\.sessionId) == ["s1", "s2", "s3"])
        #expect(failed.pageCount == 6)
        #expect(failed.message != nil)

        let missing = FakeSessionCancelAPI(.failure(.server(status: 404, code: "NOT_FOUND", message: "")))
        let (gone, _) = drawer(FakeDrawerAPI(items: items), cancelAPI: missing)
        await gone.load()
        await gone.discard(items[1])
        #expect(gone.items.map(\.sessionId) == ["s1", "s3"])
        #expect(gone.pageCount == 5)
        #expect(gone.message == nil)
    }

    // MARK: QA 후보 고침

    @Test("서버 pageCount 120, 목록 2묶음(3장, 1장) → 쌓인 종이 120쪽. s1(3장) 버리면 117쪽")
    func pileUsesServerPageCount() async throws {
        let api = FakeDrawerAPI()
        api.setItems(
            [ScanDrawerFixtures.item("s1", photos: 3), ScanDrawerFixtures.item("s2", photos: 1)], pageCount: 120)
        let (model, _) = drawer(api)
        await model.load()
        #expect(model.pageCount == 120)

        await model.discard(try #require(model.items.first))
        #expect(model.pageCount == 117)
    }

    @Test("받기 전 phase loading(빈 서랍을 그리지 않는다), 받으면 loaded. 대조군: 처음부터 실패하면 failed. 로그아웃하면 다시 loading")
    func emptyOnlyAfterLoad() async {
        let (model, _) = drawer(FakeDrawerAPI())
        #expect(model.phase == .loading)
        await model.load()
        #expect(model.phase == .loaded)
        model.clear()
        #expect(model.phase == .loading)

        let (failed, _) = drawer(FakeDrawerAPI(drawerError: .server(status: 500, code: "INTERNAL", message: "")))
        await failed.load()
        #expect(failed.phase == .failed)
    }

    @Test("나중에 고르기 직후 1장만 등록된 목록 → 사진 3장이 다 등록되길 기다린 뒤 다시 받아 3쪽. 대조군: 기다림 없이 한 번만 받으면 1쪽")
    func deferReloadsAfterRegistration() async {
        let api = FakeDrawerAPI()
        api.setItems([ScanDrawerFixtures.item("s1", photos: 1)])
        var waited: [String] = []
        let (model, _) = drawer(api) { id in
            waited.append(id)
            api.setItems([ScanDrawerFixtures.item("s1", photos: 3)])
        }
        await model.didDefer(sessionId: "s1")
        #expect(waited == ["s1"])
        #expect(api.drawerCount == 2)
        #expect(model.pageCount == 3)

        let once = FakeDrawerAPI()
        once.setItems([ScanDrawerFixtures.item("s1", photos: 1)])
        let (single, _) = drawer(once)
        await single.load()
        once.setItems([ScanDrawerFixtures.item("s1", photos: 3)])
        #expect(single.pageCount == 1)
    }

    @Test("다른 기기에서 이미 책을 정한 묶음(409 SESSION_BOOK_ALREADY_SET) → 목록에서 빠지고 시트에 문구. 대조군: 500이면 남는다")
    func alreadySetItemLeavesList() async throws {
        let gone = FakeDrawerAPI(
            items: [ScanDrawerFixtures.item("s1", photos: 2)],
            setBookResult: .failure(.server(status: 409, code: "SESSION_BOOK_ALREADY_SET", message: "")))
        let (model, reviews) = drawer(gone)
        await model.load()
        model.pickBook(for: try #require(model.items.first))
        await model.bookPicker?.start(bookId: "bk_7")
        #expect(model.items.isEmpty)
        #expect(model.pageCount == 0)
        #expect(model.bookPicker?.message != nil)
        #expect(reviews.ids.isEmpty)

        let failing = FakeDrawerAPI(
            items: [ScanDrawerFixtures.item("s1", photos: 2)],
            setBookResult: .failure(.server(status: 500, code: "INTERNAL", message: "")))
        let (kept, _) = drawer(failing)
        await kept.load()
        kept.pickBook(for: try #require(kept.items.first))
        await kept.bookPicker?.start(bookId: "bk_7")
        #expect(kept.items.map(\.sessionId) == ["s1"])
    }

    @Test("스캔에서 책 bk_1 고르기 → 스캔 세션으로 시작(scan: true). 대조군: 서랍 묶음 만들기는 부르지 않는다")
    func scanPickStartsScanSession() async throws {
        let api = FakeDrawerAPI()
        let session = try await ScanStartAPI(api: api).startSession(bookId: "bk_1")
        #expect(api.scanStarts == ["bk_1"])
        #expect(api.startCount == 0)
        #expect(session.bookId == "bk_1")
    }

    @Test("요약 scan true → 결산이 읽은 시간을 숨긴다. 대조군: scan false면 그린다. 앱을 다시 켜도 서버 값이라 같다")
    func summaryHidesReadTimeFromServer() async {
        let scan = await SummaryHarness.loaded(
            SessionSummary(readSeconds: 30, photoCount: 2, savedCount: 1, askNotification: false, scan: true))
        #expect(scan.model.hidesReadTime)

        let reading = await SummaryHarness.loaded(
            SessionSummary(readSeconds: 30, photoCount: 2, savedCount: 1, askNotification: false))
        #expect(!reading.model.hidesReadTime)
    }
}

@MainActor
final class ReviewRecorder {
    var ids: [String] = []
}
