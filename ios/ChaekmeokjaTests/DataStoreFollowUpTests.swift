import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 옛 알림(`publish`, `.onDataChange`)을 지우며 다른 길로 지킨 동작(SEO-161).
/// 한 화면이 고치거나 지운 것을 다른 화면은 `DataStore`에서 바로 보이고, 서버가 세는 값만 다시 보일 때 받는다.
@Suite
@MainActor
struct DataStoreFollowUpTests {
    // MARK: - 다른 곳에서 지움

    @Test(
        "SEO-161 V53 S13이 hl_2를 엶, 다른 곳에서 store로 hl_2를 지움 → phase .deleted, GET /highlights/{id} 0번 더. 대조군: 지우기 전 .loaded, 다른 문장 hl_3을 지우면 .loaded 그대로"
    )
    func highlightDetailBecomesDeletedFromStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        let model = Self.highlightDetail(store, id: "hl_2")
        await model.onAppear()
        #expect(model.phase == .loaded)
        let detailsBefore = server.callCount(.detail)

        // 대조군: 다른 문장을 지우면 그대로.
        try await store.deleteHighlight(id: "hl_3")
        #expect(model.phase == .loaded)

        try await store.deleteHighlight(id: "hl_2")

        #expect(server.deleteIDs == ["hl_3", "hl_2"])
        #expect(model.phase == .deleted)
        #expect(server.callCount(.detail) == detailsBefore)
    }

    @Test(
        "SEO-161 V54 S18이 act_1을 엶, 다른 곳에서 store로 act_1을 지움 → phase .notFound, GET /actions/{id} 0번 더. 대조군: 다른 해보기 act_2를 지우면 .loaded 그대로"
    )
    func actionDetailBecomesNotFoundFromStore() async throws {
        let actions = StoreFakeActionServer()
        let store = StoreActionFixtures.store(actions)
        let model = Self.actionDetail(store)
        await model.onAppear()
        try #require(model.phase == .loaded)
        #expect(actions.detailIDs == ["act_1"])

        try await store.deleteAction(id: "act_2")
        #expect(model.phase == .loaded)

        try await store.deleteAction(id: "act_1")

        #expect(model.phase == .notFound)
        #expect(actions.detailIDs == ["act_1"])
    }

    @Test(
        "SEO-161 V55 S16이 hl_2 카드를 엶, 다른 곳에서 store로 hl_2를 지움 → phase .deleted, GET 0번 더. 대조군: 지우기 전 .loaded"
    )
    func reviewCardBecomesDeletedFromStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let detail = SimilarHighlightServer(base: server, similar: FollowUpFixtures.similar)
        let store = FollowUpFixtures.store(highlights: server, detail: detail)
        let model = Self.reviewCard(store)
        await model.load()
        #expect(model.phase == .loaded)
        let detailsBefore = server.callCount(.detail)

        try await store.deleteHighlight(id: "hl_2")

        #expect(model.phase == .deleted)
        #expect(server.callCount(.detail) == detailsBefore)
        #expect(detail.similarCount == 1)
    }

    // MARK: - 다른 곳에서 고친 연관·출처 문장

    @Test(
        "SEO-161 V56 S16 카드의 연관 있는 문장 hl_3 → 다른 곳에서 hl_3을 \"고친 글\"로 → similar.text \"고친 글\", GET 0번 더 / hl_3을 지움 → similar가 다음 hl_4 / hl_4도 지움 → nil. 대조군: 고치기 전 \"문장 3\""
    )
    func reviewCardSimilarFollowsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let detail = SimilarHighlightServer(base: server, similar: FollowUpFixtures.similar)
        let store = FollowUpFixtures.store(highlights: server, detail: detail)
        let model = Self.reviewCard(store)
        await model.load()
        try #require(model.similar?.id == "hl_3")
        #expect(model.similar?.text == "문장 3")
        let detailsBefore = server.callCount(.detail)

        _ = try await store.editHighlight(id: "hl_3", text: "고친 글", method: .manual)

        #expect(model.similar?.id == "hl_3")
        #expect(model.similar?.text == "고친 글")
        #expect(server.callCount(.detail) == detailsBefore)
        #expect(detail.similarCount == 1)

        try await store.deleteHighlight(id: "hl_3")
        #expect(model.similar?.id == "hl_4")
        #expect(model.similar?.text == "문장 4")

        try await store.deleteHighlight(id: "hl_4")
        #expect(model.similar == nil)
        #expect(server.callCount(.detail) == detailsBefore)
        #expect(detail.similarCount == 1)
    }

    @Test(
        "SEO-161 V57 S18 출처 문장 카드(hl_1) → 다른 곳에서 hl_1을 \"고친 글\"로 → 카드 글 \"고친 글\", GET 0번 더 / hl_1을 지움 → 카드가 지운 상태(누를 수 없음), GET 0번 더. 대조군: 고치기 전 \"문장 1\", 누를 수 있음"
    )
    func actionSourceCardFollowsStore() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let actions = StoreFakeActionServer()
        let store = StoreActionFixtures.store(actions, highlights: highlights)
        let model = Self.actionDetail(store)
        await model.onAppear()
        try #require(model.sourceCards.count == 1)
        #expect(model.sourceCards[0].text == "문장 1")
        #expect(model.sourceCards[0].isSelectable)
        let actionGets = actions.getCount
        let highlightGets = highlights.callCount(.list) + highlights.callCount(.detail)

        _ = try await store.editHighlight(id: "hl_1", text: "고친 글", method: .manual)

        #expect(model.sourceCards.map(\.text) == ["고친 글"])
        #expect(model.sourceCards[0].isDeleted == false)

        try await store.deleteHighlight(id: "hl_1")

        #expect(model.sourceCards.count == 1)
        #expect(model.sourceCards[0].isDeleted)
        #expect(!model.sourceCards[0].isSelectable)
        #expect(model.sourceCards[0].text != "고친 글")
        #expect(actions.getCount == actionGets)
        #expect(highlights.callCount(.list) + highlights.callCount(.detail) == highlightGets)
    }

    @Test(
        "SEO-161 V58 S13 연관 있는 문장 줄 [hl_3, hl_4] → 다른 곳에서 hl_3을 \"고친 글\"로 → 그 줄 \"고친 글\" / hl_4를 지움 → 줄 [hl_3], GET 0번 더. 대조군: 고치기 전 \"문장 3\", \"문장 4\""
    )
    func highlightDetailSimilarFollowsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let detail = SimilarHighlightServer(base: server, similar: FollowUpFixtures.similar)
        let store = FollowUpFixtures.store(highlights: server, detail: detail)
        let model = Self.highlightDetail(store, id: "hl_2")
        await model.onAppear()
        try #require(model.similar.map(\.id) == ["hl_3", "hl_4"])
        #expect(model.similar.map(\.text) == ["문장 3", "문장 4"])
        let detailsBefore = server.callCount(.detail)

        _ = try await store.editHighlight(id: "hl_3", text: "고친 글", method: .manual)
        #expect(model.similar.map(\.text) == ["고친 글", "문장 4"])

        try await store.deleteHighlight(id: "hl_4")
        #expect(model.similar.map(\.id) == ["hl_3"])
        #expect(model.similar.map(\.text) == ["고친 글"])

        #expect(server.callCount(.detail) == detailsBefore)
        #expect(detail.similarCount == 1)
    }

    // MARK: - 다시 보일 때 다시 받기

    @Test(
        "SEO-161 V59 S12를 연 뒤 다른 곳에서 쪽수를 고침(updateHighlightPage) → S12 onAppear에 GET /highlights 1번 더. 대조군: 바뀐 것 없이 onAppear → 0번 더"
    )
    func mySentencesRefetchesAfterPageChange() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreBookFixtures.store(books, highlights: highlights)
        let model = Self.mySentences(store)
        await model.onAppear()
        try #require(Self.allListCalls(highlights) == 1)

        // 대조군: 바뀐 것 없음.
        await model.onAppear()
        #expect(Self.allListCalls(highlights) == 1)

        store.updateHighlightPage(id: "hl_2", page: 20)
        await model.onAppear()

        #expect(Self.allListCalls(highlights) == 2)
    }

    @Test(
        "SEO-161 V60 S15를 연 뒤 다른 곳에서 쪽수를 고침(updateHighlightPage) → didBecomeVisible에 이 책 GET /highlights 1번 더. 대조군: 바뀐 것 없이 didBecomeVisible → 0번 더"
    )
    func bookDetailRefetchesAfterPageChange() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let model = Self.bookDetail(store)
        await model.onAppear()
        try #require(Self.bookListCalls(highlights) == 1)

        await model.didBecomeVisible()
        #expect(Self.bookListCalls(highlights) == 1)

        store.updateHighlightPage(id: "hl_2", page: 20)
        await model.didBecomeVisible()

        #expect(Self.bookListCalls(highlights) == 2)
    }

    @Test(
        "SEO-161 V61 S12를 연 뒤 다른 곳에서 문장 hl_2를 지움 → S12 onAppear에 GET /books 1번 더, GET /highlights 0번 더. 대조군: 바뀐 것 없이 onAppear → GET /books 0번 더"
    )
    func mySentencesRefetchesBooksAfterDelete() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        let store = StoreBookFixtures.store(books, highlights: highlights)
        let model = Self.mySentences(store)
        await model.onAppear()
        try #require(books.callCount(.all) == 1)

        await model.onAppear()
        #expect(books.callCount(.all) == 1)

        try await store.deleteHighlight(id: "hl_2")
        await model.onAppear()

        #expect(books.callCount(.all) == 2)
        #expect(Self.allListCalls(highlights) == 1)
        #expect(model.rows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
    }

    @Test(
        "SEO-161 V62 서재를 연 뒤 다른 곳에서 문장 hl_2를 지움 → 서재 onAppear에 GET /library 1번 더. 대조군: 바뀐 것 없이 onAppear → 0번 더"
    )
    func libraryRefetchesAfterDelete() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(StoreFakeBookServer(), highlights: highlights)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let libraryAPI = FakeLibraryAPI(.success(StoreBookFixtures.library))
        let model = Self.library(store, libraryAPI: libraryAPI, directory: directory, defaults: defaults)
        await model.onAppear()
        try #require(libraryAPI.callCount == 1)

        await model.onAppear()
        #expect(libraryAPI.callCount == 1)

        try await store.deleteHighlight(id: "hl_2")
        await model.onAppear()

        #expect(libraryAPI.callCount == 2)
    }

    // MARK: - 겹친 요청

    @Test(
        "SEO-161 V63 (MY-06 V36) 해보기 목록에서 act_2 체크 PATCH가 도는 동안 dataDidChange → GET /actions 0번 더. 대조군: PATCH가 없을 때 dataDidChange → GET /actions 1번 이상 더",
        .timeLimit(.minutes(1))
    )
    func actionListSkipsReloadWhileToggling() async throws {
        let actions = StoreFakeActionServer()
        let store = StoreActionFixtures.store(actions)
        let list = Self.actionList(store)
        await list.appear()
        try #require(list.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])

        // 대조군: PATCH 없음.
        let beforeControl = actions.listCalls.count
        await list.dataDidChange()
        #expect(actions.listCalls.count > beforeControl)

        actions.hold(.update, call: 1)
        let toggling = Task { await list.toggle(id: "act_2") }
        await actions.arrival(.update, calls: 1)
        let listsBefore = actions.listCalls.count
        await list.dataDidChange()
        #expect(actions.listCalls.count == listsBefore)

        actions.release(.update, call: 1)
        await toggling.value
        #expect(actions.updateCalls.map(\.id) == ["act_2"])
    }

    @Test(
        "SEO-161 V64 (LIB-04 V34) S15 다시 받기 둘이 겹침: 먼저 시작한 GET /books/{id}(문장 5개)가 나중 것(문장 4개)보다 늦게 옴 → \"문장 4개 모두 보기\" 그대로. 대조군: 처음 열 때 \"문장 5개 모두 보기\"",
        .timeLimit(.minutes(1))
    )
    func bookDetailIgnoresLateResponse() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let books = StoreFakeBookServer()
        books.scriptDetail(
            .success(FollowUpFixtures.bookOne(highlightCount: 5)),
            .success(FollowUpFixtures.bookOne(highlightCount: 5)),
            .success(FollowUpFixtures.bookOne(highlightCount: 4)))
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let model = Self.bookDetail(store)
        await model.onAppear()
        #expect(model.allHighlightsText == "문장 5개 모두 보기")

        books.hold(.detail, call: 2)
        store.updateHighlightPage(id: "hl_2", page: 20)
        let late = Task { await model.didBecomeVisible() }
        await books.arrival(.detail, calls: 2)
        store.updateHighlightPage(id: "hl_2", page: 21)
        await model.didBecomeVisible()
        #expect(model.allHighlightsText == "문장 4개 모두 보기")

        books.release(.detail, call: 2)
        await late.value

        #expect(books.callCount(.detail) == 3)
        #expect(model.allHighlightsText == "문장 4개 모두 보기")
    }

    // MARK: - 도우미

    /// 내 문장이 부르는 `GET /highlights`(책 없이)의 수.
    private static func allListCalls(_ server: StoreFakeHighlightServer) -> Int {
        server.listCalls.filter { $0.bookId == nil }.count
    }

    /// 책 상세가 부르는 `GET /highlights?bookId=bk_1`의 수.
    private static func bookListCalls(_ server: StoreFakeHighlightServer) -> Int {
        server.listCalls.filter { $0.bookId == "bk_1" }.count
    }

    private static func highlightDetail(_ store: DataStore, id: String) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(id: id, store: store, now: { now }, timeZone: StoreFixtures.seoul)
    }

    private static func reviewCard(_ store: DataStore) -> ReviewCardModel {
        let now = StoreFixtures.now
        return ReviewCardModel(
            highlightId: "hl_2", reviewId: "rv_1", store: store, now: { now }, timeZone: StoreFixtures.seoul,
            onClose: {})
    }

    private static func actionDetail(_ store: DataStore) -> ActionDetailModel {
        let now = StoreFixtures.now
        return ActionDetailModel(
            id: "act_1",
            store: store,
            contentMaxLength: nil,
            openRoute: { _ in },
            onDeleted: { _ in },
            now: { now },
            timeZone: StoreFixtures.seoul
        )
    }

    private static func actionList(_ store: DataStore) -> ActionListModel {
        let now = StoreFixtures.now
        return ActionListModel(
            store: store,
            bookId: nil,
            now: { now },
            timeZone: StoreFixtures.seoul,
            clock: ManualClock(),
            isVoiceOverRunning: { false }
        )
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: store, bookId: nil, now: { now }, timeZone: StoreFixtures.seoul, searchDelay: .milliseconds(300))
    }

    private static func bookDetail(_ store: DataStore) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            titleMaxLength: nil,
            authorMaxLength: nil,
            openRoute: { _ in },
            onBookChanged: {},
            onDeleted: {},
            now: { now },
            timeZone: StoreFixtures.seoul,
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in }
        )
    }

    private static func library(
        _ store: DataStore, libraryAPI: FakeLibraryAPI, directory: TestDirectory, defaults: TestDefaults
    ) -> LibraryModel {
        LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory.url),
            userID: LibraryFixtures.userA,
            isSignedIn: { true },
            bookAddAPI: NoBookAddAPI(),
            bookTitleMaxLength: nil,
            bookAuthorMaxLength: nil,
            openReviewCard: { _, _ in },
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in },
            isCovered: { false },
            guideStore: GuideStore(defaults: defaults.defaults),
            store: store
        )
    }
}
