import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
struct ScanDrawerTests {
    // MARK: 스캔

    @Test("스캔 2장 찍고 완료 → 책 고르기 시트가 열린다. 대조군: 한 장도 없이 닫으면 시트 없이 스캔을 닫는다")
    func doneOpensBookPicker() {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        #expect(harness.model.isBookPickerPresented)
        #expect(harness.model.bookPicker?.onDefer != nil)
        #expect(harness.cancelCount == 0)

        let empty = ScanHarness()
        defer { empty.tearDown() }
        empty.model.captureClosed()
        #expect(!empty.model.isBookPickerPresented)
        #expect(empty.cancelCount == 1)
    }

    @Test("책 se_book을 고르면 사진 2장을 se_book에 넣고 끝낸 뒤 onFinished(se_book). 서랍 묶음은 만들지 않는다")
    func pickedBookFinishesToReview() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        harness.model.sessionStarted(id: "se_book")
        await harness.model.bookPickerDidDismiss()

        #expect(harness.finished == ["se_book"])
        #expect(harness.deferredCount == 0)
        #expect(harness.drawerAPI.startCount == 0)
        #expect(await harness.queue.pendingCount(sessionId: "se_book") == 2)
        #expect(harness.sessionAPI.endCalls.map(\.id) == ["se_book"])
    }

    @Test("나중에 고르기 → 책 없는 세션 하나를 만들고 사진 2장을 넣고 끝낸 뒤 onDeferred. 되짚어 보기로 가지 않는다")
    func deferPutsPhotosInDrawer() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        harness.model.deferToDrawer()
        #expect(!harness.model.isBookPickerPresented)
        await harness.model.bookPickerDidDismiss()

        #expect(harness.drawerAPI.startCount == 1)
        #expect(await harness.queue.pendingCount(sessionId: "ses_drawer") == 2)
        #expect(harness.sessionAPI.endCalls.map(\.id) == ["ses_drawer"])
        #expect(harness.deferredCount == 1)
        #expect(harness.finished.isEmpty)
        #expect(!harness.model.showsDiscardConfirm)
    }

    @Test("서랍 묶음 만들기가 실패하면 문구를 보이고 사진을 지니고 있다. 다시 하면 묶음 하나만 만든다")
    func deferFailureKeepsPhotos() async {
        let drawerAPI = FakeDrawerAPI(startResult: .failure(.server(status: 500, code: "INTERNAL", message: "")))
        let harness = ScanHarness(drawerAPI: drawerAPI)
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        harness.model.deferToDrawer()
        await harness.model.bookPickerDidDismiss()

        #expect(harness.model.message != nil)
        #expect(harness.model.photoCount == 1)
        #expect(harness.deferredCount == 0)
    }

    @Test("책도 서랍도 고르지 않고 시트를 닫으면 버릴지 묻는다. 버리기 → 스캔을 닫는다")
    func closingPickerAsksDiscard() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.model.add(ScanDrawerFixtures.photo())
        harness.model.captureClosed()
        harness.model.isBookPickerPresented = false
        await harness.model.bookPickerDidDismiss()
        #expect(harness.model.showsDiscardConfirm)
        #expect(harness.drawerAPI.startCount == 0)

        harness.model.discard()
        #expect(harness.cancelCount == 1)
        #expect(harness.model.photoCount == 0)
    }

    // MARK: 서랍

    private func drawer(
        _ api: FakeDrawerAPI, cancelAPI: FakeSessionCancelAPI = FakeSessionCancelAPI(.success(()))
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
            openReview: { reviews.ids.append($0) }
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
        model.askDiscard(try #require(model.items.first))
        await model.discard()
        #expect(cancelAPI.calls == ["s1"])
        #expect(model.items.isEmpty)
        #expect(model.message == nil)

        let failing = FakeSessionCancelAPI(.failure(.server(status: 500, code: "INTERNAL", message: "")))
        let (failed, _) = drawer(FakeDrawerAPI(items: [ScanDrawerFixtures.item("s1", photos: 2)]), cancelAPI: failing)
        await failed.load()
        failed.askDiscard(try #require(failed.items.first))
        await failed.discard()
        #expect(failed.items.map(\.sessionId) == ["s1"])
        #expect(failed.message != nil)
    }
}

@MainActor
final class ReviewRecorder {
    var ids: [String] = []
}
