import APIClient
import Foundation
import Observation
import Testing

@testable import Chaekmeokja

/// 문장을 보이는 화면 5개가 한 `DataStore`를 읽는지(SEO-157). 한 곳에서 바꾸면 다른 화면이 다시 받지 않고 새 값을 보인다.
@Suite
@MainActor
struct DataStoreSharedScreensTests {
    // MARK: - 화면 모델이 DataStore를 읽음

    @Test("MY-01 S12가 store로 줄 4개 → 다른 곳에서 editHighlight(hl_2) → 그 줄 \"고친 글\", GET /highlights 0번 더. 대조군: 다른 줄 그대로")
    func mySentencesReadsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.screensStore(server)
        let model = Self.mySentences(store)
        await model.onAppear()
        try #require(model.rows.map(\.text) == ["문장 1", "문장 2", "문장 3", "문장 4"])
        let listsBefore = server.callCount(.list)

        _ = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)

        #expect(model.rows.map(\.text) == ["문장 1", "고친 글", "문장 3", "문장 4"])
        #expect(server.callCount(.list) == listsBefore)
    }

    @Test("LIB-04 S15가 store로 \"이 책의 문장\" 3줄 → 다른 곳에서 editHighlight(hl_3) → 그 줄 \"고친 글\". 대조군: 다른 줄 그대로")
    func bookDetailReadsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.screensStore(server)
        let model = Self.bookDetail(store)
        await model.onAppear()
        try #require(model.highlightRows.map(\.text) == ["문장 1", "문장 2", "문장 3"])
        #expect(server.listCalls.map(\.bookId) == ["bk_1"])

        _ = try await store.editHighlight(id: "hl_3", text: "고친 글", method: .manual)

        #expect(model.highlightRows.map(\.text) == ["문장 1", "문장 2", "고친 글"])
    }

    @Test("MY-03 S13이 store로 hl_2를 엶 → 다른 곳에서 editHighlight(hl_2) → detail.text \"고친 글\", GET /highlights/{id} 0번 더")
    func highlightDetailReadsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        let model = Self.highlightDetail(store)
        await model.onAppear()
        try #require(model.detail?.text == "문장 2")
        #expect(server.detailIDs == ["hl_2"])

        _ = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)

        #expect(model.detail?.text == "고친 글")
        #expect(server.detailIDs == ["hl_2"])
    }

    @Test("RVW-03 S16이 store로 hl_2 카드를 엶 → 다른 곳에서 editHighlight(hl_2) → quotedText “고친 글”, GET 0번 더")
    func reviewCardReadsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        let now = StoreFixtures.now
        let model = ReviewCardModel(
            highlightId: "hl_2", reviewId: "rv_1", store: store, now: { now }, timeZone: StoreFixtures.seoul,
            onClose: {})
        await model.load()
        try #require(model.quotedText == "\u{201C}문장 2\u{201D}")
        let detailsBefore = server.callCount(.detail)

        _ = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)

        #expect(model.detail?.text == "고친 글")
        #expect(model.quotedText == "\u{201C}고친 글\u{201D}")
        #expect(server.callCount(.detail) == detailsBefore)
    }

    @Test(
        "LIB-01 서재의 최근 문장 hl_9·hl_8과 오늘의 문장 hl_9 → store에서 hl_9를 \"고친 글\"로 → 최근 줄·오늘의 문장 카드가 \"고친 글\" / hl_8을 지움 → 최근 문장 [hl_9]. 대조군: store에 없을 때는 GET /library 글"
    )
    func libraryReadsStore() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let server = StoreFakeHighlightServer(StoreFixtures.libraryHighlights)
        let store = StoreFixtures.store(server)
        let libraryAPI = FakeLibraryAPI(.success(LibraryFixtures.full()))
        let model = LibraryModel(
            libraryAPI: libraryAPI, cache: LibraryCache(directory: directory.url), userID: LibraryFixtures.userA,
            store: store)
        await model.onAppear()

        // 대조군: store가 아직 모르는 문장은 서재 응답의 글.
        #expect(model.recentHighlights.map(\.text) == ["작은 습관이 큰 차이를 만든다", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}작은 습관이 큰 차이를 만든다\u{201D}")

        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.editHighlight(id: "hl_9", text: "고친 글", method: .manual)

        #expect(model.recentHighlights.map(\.id) == ["hl_9", "hl_8"])
        #expect(model.recentHighlights.map(\.text) == ["고친 글", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}고친 글\u{201D}")

        try await store.deleteHighlight(id: "hl_8")

        #expect(model.recentHighlights.map(\.id) == ["hl_9"])
        #expect(libraryAPI.callCount == 1)
    }

    // MARK: - 화면끼리

    @Test(
        "MY-05 S12·S15·S13이 한 store를 씀, S13에서 hl_2를 \"고친 글\"로 저장 → 다시 받은 GET이 오기 전에 S15·S12 줄이 \"고친 글\". 대조군: 저장 전에는 \"문장 2\", 다른 줄 그대로",
        .timeLimit(.minutes(1))
    )
    func editShowsOnOtherScreensBeforeRefetch() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.screensStore(server)
        let mySentences = Self.mySentences(store)
        let book = Self.bookDetail(store)
        let detail = Self.highlightDetail(store)
        await mySentences.onAppear()
        await book.onAppear()
        await detail.onAppear()

        // 대조군: 저장 전.
        #expect(mySentences.rows.map(\.text) == ["문장 1", "문장 2", "문장 3", "문장 4"])
        #expect(book.highlightRows.map(\.text) == ["문장 1", "문장 2", "문장 3"])

        // 이제부터 오는 GET은 풀 때까지 돌아오지 않는다.
        server.holdFromNextCall(.list, .detail)
        detail.startEdit()
        detail.editText = "고친 글"
        let saving = Task { await detail.saveEdit() }
        await server.arrival(.edit, calls: 1)
        await Self.waitUntil {
            mySentences.rows.map(\.text) == ["문장 1", "고친 글", "문장 3", "문장 4"]
                && book.highlightRows.map(\.text) == ["문장 1", "고친 글", "문장 3"]
        }

        #expect(server.editCalls.map(\.text) == ["고친 글"])
        #expect(mySentences.rows.map(\.text) == ["문장 1", "고친 글", "문장 3", "문장 4"])
        #expect(book.highlightRows.map(\.text) == ["문장 1", "고친 글", "문장 3"])
        #expect(detail.detail?.text == "고친 글")

        server.releaseAll()
        await saving.value
        #expect(mySentences.rows.map(\.text) == ["문장 1", "고친 글", "문장 3", "문장 4"])
    }

    @Test(
        "MY-04 S12·S13이 한 store를 씀, S13에서 hl_2를 지움 → 다시 받기 전에 S12 줄 [hl_1, hl_3, hl_4], bk_1 문장 수 오래됨. 대조군: 지우기 전 오래되지 않음, bk_2는 오래되지 않음",
        .timeLimit(.minutes(1))
    )
    func deleteLeavesListAndMarksCountStale() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.screensStore(server)
        let mySentences = Self.mySentences(store)
        let detail = Self.highlightDetail(store)
        await mySentences.onAppear()
        await detail.onAppear()

        // 대조군: 지우기 전.
        #expect(mySentences.rows.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])
        #expect(!store.isHighlightCountStale(bookId: "bk_1"))

        server.holdFromNextCall(.list, .detail)
        detail.startDelete()
        let deleting = Task { await detail.confirmDelete() }
        await server.arrival(.delete, calls: 1)
        await Self.waitUntil { mySentences.rows.map(\.id) == ["hl_1", "hl_3", "hl_4"] }

        #expect(server.deleteIDs == ["hl_2"])
        #expect(mySentences.rows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
        #expect(store.isHighlightCountStale(bookId: "bk_1"))
        #expect(!store.isHighlightCountStale(bookId: "bk_2"))

        server.releaseAll()
        await deleting.value
        #expect(mySentences.rows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
    }

    // MARK: - 도우미

    /// 조건이 참이 될 때까지 기다린다. 시계로 기다리지 않고 `@Observable` 값이 바뀔 때마다 다시 본다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    private static func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    continuation.resume()
                }
            }
        }
    }

    /// 문장 서버와, S12 책 시트·S15 책·해보기 가짜를 넣은 store.
    private static func screensStore(_ server: StoreFakeHighlightServer) -> DataStore {
        DataStore(
            highlightsAPI: server, highlightDetailAPI: server, highlightEditAPI: server,
            allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books)),
            bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(highlightCount: 3))),
            actionsAPI: FakeActionsAPI(
                todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)]))
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(store: store, now: { now }, timeZone: StoreFixtures.seoul)
    }

    private static func bookDetail(_ store: DataStore) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            openRoute: { _ in },
            now: { now },
            timeZone: StoreFixtures.seoul
        )
    }

    private static func highlightDetail(_ store: DataStore) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(id: "hl_2", store: store, now: { now }, timeZone: StoreFixtures.seoul)
    }
}
