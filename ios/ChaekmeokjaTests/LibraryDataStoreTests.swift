import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재의 책과 문장을 `DataStore`에서 읽는지(SEO-173). 파일 캐시는 연결이 없을 때 `DataStore`를 채우는 재료다.
@Suite
@MainActor
struct LibraryDataStoreTests {
    // MARK: - 서재가 DataStore에서 읽음

    @Test(
        "SEO-173 GET /library 200 → DataStore의 서재 줄로 bk_1·hl_9·hl_8·오늘의 문장 hl_9가 읽힘. 대조군: 받기 전 hasLibrary false, 줄 nil"
    )
    func libraryResponseGoesIntoStore() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let store = DataStore()
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            cache: LibraryCache(directory: directory.url), defaults: defaults)

        // 대조군: 받기 전에는 서재 줄이 없다.
        #expect(!store.hasLibrary)
        #expect(store.libraryBook(id: "bk_1") == nil)
        #expect(store.libraryHighlight(id: "hl_9") == nil)
        #expect(store.libraryTodayHighlight(id: "hl_9") == nil)

        await model.onAppear()

        #expect(store.hasLibrary)
        #expect(
            store.libraryBook(id: "bk_1")
                == Library.ReadingBook(id: "bk_1", title: "아주 작은 습관의 힘", highlightCount: 12))
        #expect(store.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(store.libraryHighlight(id: "hl_8")?.text == "새는 알에서 나오려고 투쟁한다")
        #expect(store.libraryTodayHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(store.libraryTodayHighlight(id: "hl_9")?.page == 132)
    }

    @Test(
        "SEO-173 서재를 받은 뒤 DataStore의 서재 줄만 바꿈(putLibrary, 같은 ID) → 표지·최근 문장·오늘의 문장 카드·library가 새 값, GET /library 1번. 대조군: 바꾸기 전에는 GET 값"
    )
    func libraryScreenReadsRowsFromStore() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let store = DataStore()
        let libraryAPI = FakeLibraryAPI(.success(LibraryFixtures.full()))
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: libraryAPI, cache: LibraryCache(directory: directory.url), defaults: defaults)
        await model.onAppear()

        // 대조군: GET 값.
        #expect(model.readingBooks.map(\.title) == ["아주 작은 습관의 힘"])
        #expect(model.recentHighlights.map(\.text) == ["작은 습관이 큰 차이를 만든다", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}작은 습관이 큰 차이를 만든다\u{201D}")

        store.putLibrary(LibraryStoreFixtures.changedRows, number: store.nextRequestNumber())

        #expect(model.readingBooks.map(\.title) == ["서재 새 제목"])
        #expect(model.readingBooks.map(\.highlightCount) == [20])
        #expect(model.readingBooks == [Library.ReadingBook(id: "bk_1", title: "서재 새 제목", highlightCount: 20)])
        #expect(model.recentHighlights.map(\.id) == ["hl_9", "hl_8"])
        #expect(model.recentHighlights.map(\.text) == ["서재 새 글", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}서재 새 글\u{201D}")
        #expect(model.library?.readingBooks.map(\.title) == ["서재 새 제목"])
        #expect(model.library?.recentHighlights.map(\.text) == ["서재 새 글", "새는 알에서 나오려고 투쟁한다"])
        // 서재에만 있는 칸은 화면 모델 것 그대로.
        #expect(model.visiblePending.map(\.sessionId) == ["ses_3", "ses_2"])
        #expect(model.library?.finishedBookCount == 4)
        #expect(libraryAPI.callCount == 1)
    }

    // MARK: - 연결 실패와 파일

    @Test(
        "SEO-173 GET /library 연결 실패, 파일 있음 → 파일의 책·문장이 보이고 DataStore에 들어감, 연결 없음 띠, 독서 시작 꺼짐(누르면 시트 없음). 대조군: 파일 없음 → 불러오지 못함, DataStore 빔"
    )
    func offlineFillsStoreFromFile() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let cache = LibraryCache(directory: directory.url)
        cache.save(LibraryStoreFixtures.cached, userID: LibraryFixtures.userA)
        let store = DataStore()
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)), cache: cache,
            defaults: defaults)

        await model.onAppear()

        #expect(model.phase == .loaded)
        #expect(model.readingBooks.map(\.title) == ["아주 작은 습관의 힘"])
        #expect(model.recentHighlights.map(\.text) == ["작은 습관이 큰 차이를 만든다", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}작은 습관이 큰 차이를 만든다\u{201D}")
        #expect(model.isOffline)
        #expect(model.offlineBanner == "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요")
        #expect(!model.canStartReading)
        model.startReading()
        #expect(!model.isBookPickerPresented)
        #expect(!model.isBookAddPresented)
        #expect(store.hasLibrary)
        #expect(store.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(store.libraryBook(id: "bk_1")?.title == "아주 작은 습관의 힘")

        // 대조군: 파일 없음
        let emptyDirectory = TestDirectory()
        defer { emptyDirectory.tearDown() }
        let emptyStore = DataStore()
        let noFile = LibraryStoreFixtures.model(
            store: emptyStore, libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            cache: LibraryCache(directory: emptyDirectory.url), defaults: defaults)

        await noFile.onAppear()

        #expect(noFile.phase == .failed)
        #expect(noFile.library == nil)
        #expect(noFile.recentHighlights.isEmpty)
        #expect(noFile.offlineBanner == nil)
        #expect(!emptyStore.hasLibrary)
    }

    @Test(
        "SEO-173 파일로 채운 오프라인 서재 → 새로 고침에 GET /library 200 → 서버 값으로 바뀜, 띠 없음, 독서 시작 켜짐(누르면 책 고르기), 파일도 새 값. 대조군: 200 전에는 파일 값"
    )
    func serverResponseReplacesFileValues() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let cache = LibraryCache(directory: directory.url)
        cache.save(LibraryStoreFixtures.cached, userID: LibraryFixtures.userA)
        let store = DataStore()
        let libraryAPI = FakeLibraryAPI(
            .failure(LibraryFixtures.offline), .success(LibraryStoreFixtures.fresh))
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: libraryAPI, cache: cache, defaults: defaults)
        await model.onAppear()

        // 대조군: 파일 값.
        try #require(model.isOffline)
        #expect(model.recentHighlights.map(\.id) == ["hl_9", "hl_8"])

        await model.refresh()

        #expect(libraryAPI.callCount == 2)
        #expect(model.phase == .loaded)
        #expect(!model.isOffline)
        #expect(model.offlineBanner == nil)
        #expect(model.canStartReading)
        #expect(model.readingBooks.map(\.title) == ["서버 새 제목"])
        #expect(model.readingBooks.map(\.highlightCount) == [13])
        #expect(model.recentHighlights.map(\.id) == ["hl_9", "hl_7"])
        #expect(model.recentHighlights.map(\.text) == ["서버 새 글", "서버 오늘 문장"])
        #expect(model.todayCard?.quotedText == "\u{201C}서버 오늘 문장\u{201D}")
        #expect(model.library?.finishedBookCount == 7)
        #expect(model.library == LibraryStoreFixtures.fresh)
        #expect(store.libraryHighlight(id: "hl_9")?.text == "서버 새 글")
        #expect(store.libraryHighlight(id: "hl_8") == nil)
        #expect(store.libraryBook(id: "bk_1")?.title == "서버 새 제목")
        #expect(cache.load(userID: LibraryFixtures.userA) == LibraryStoreFixtures.fresh)

        model.startReading()
        #expect(model.isBookPickerPresented)
    }

    // MARK: - 파일 값은 가장 오래된 요청

    @Test(
        "SEO-173 빈 DataStore에 fillLibraryFromCache → 파일 값. 대조군: putLibrary(서버) 뒤 fillLibraryFromCache → 서버 값 그대로, 파일에만 있는 hl_8 없음"
    )
    func fillOnlyFillsEmptyStore() {
        let empty = DataStore()
        empty.fillLibraryFromCache(LibraryStoreFixtures.cached)

        #expect(empty.hasLibrary)
        #expect(empty.libraryBook(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(empty.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(empty.libraryHighlight(id: "hl_8")?.text == "새는 알에서 나오려고 투쟁한다")
        #expect(empty.libraryTodayHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")

        let served = DataStore()
        served.putLibrary(LibraryStoreFixtures.fresh, number: served.nextRequestNumber())
        served.fillLibraryFromCache(LibraryStoreFixtures.cached)

        #expect(served.libraryBook(id: "bk_1")?.title == "서버 새 제목")
        #expect(served.libraryHighlight(id: "hl_9")?.text == "서버 새 글")
        #expect(served.libraryHighlight(id: "hl_8") == nil)
        #expect(served.libraryTodayHighlight(id: "hl_7")?.text == "서버 오늘 문장")
        #expect(served.libraryTodayHighlight(id: "hl_9") == nil)
    }

    @Test(
        "SEO-173 GET /library를 시작(번호 받음) → 그 뒤 파일로 채움 → 늦게 온 그 응답 putLibrary → 서버 값, 파일에만 있는 hl_8 없음"
    )
    func serverResponseStartedBeforeFillStillWins() throws {
        let store = DataStore()
        let number = store.nextRequestNumber()
        store.fillLibraryFromCache(LibraryStoreFixtures.cached)
        try #require(store.libraryHighlight(id: "hl_8") != nil)

        store.putLibrary(LibraryStoreFixtures.fresh, number: number)

        #expect(store.libraryBook(id: "bk_1")?.title == "서버 새 제목")
        #expect(store.libraryHighlight(id: "hl_9")?.text == "서버 새 글")
        #expect(store.libraryHighlight(id: "hl_8") == nil)
        #expect(store.libraryTodayHighlight(id: "hl_7")?.text == "서버 오늘 문장")
    }

    @Test(
        "SEO-173 뒤에 시작한 서재 응답을 넣은 뒤 앞서 시작한 응답이 늦게 옴 → 뒤 값 그대로. 대조군: 더 뒤에 시작한 응답은 덮음"
    )
    func lateOlderLibraryResponseIsIgnored() {
        let store = DataStore()
        let older = store.nextRequestNumber()
        let newer = store.nextRequestNumber()
        store.putLibrary(LibraryStoreFixtures.fresh, number: newer)

        store.putLibrary(LibraryStoreFixtures.cached, number: older)

        #expect(store.libraryHighlight(id: "hl_9")?.text == "서버 새 글")
        #expect(store.libraryHighlight(id: "hl_8") == nil)

        // 대조군
        store.putLibrary(LibraryStoreFixtures.cached, number: store.nextRequestNumber())

        #expect(store.libraryHighlight(id: "hl_9")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(store.libraryHighlight(id: "hl_8")?.text == "새는 알에서 나오려고 투쟁한다")
    }

    // MARK: - 다른 화면에서 고치거나 지움

    @Test(
        "SEO-173 서재가 hl_9·hl_8을 보임 → 다른 화면에서 hl_9 본문 고침·hl_8 쪽수 77·hl_8 지움 → 최근 문장·오늘의 문장 카드·libraryHighlight가 바로 바뀜, GET /library 1번. 대조군: 문장을 지운 뒤 서재가 다시 보이면 서버가 센 문장 수를 다시 받음(2번, 11)"
    )
    func highlightChangesShowWithoutRefetch() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let store = StoreBookFixtures.store(
            StoreFakeBookServer(), highlights: StoreFakeHighlightServer(StoreFixtures.libraryHighlights))
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let libraryAPI = FakeLibraryAPI(.success(LibraryFixtures.full()), .success(LibraryStoreFixtures.afterDelete))
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: libraryAPI, cache: LibraryCache(directory: directory.url), defaults: defaults)
        await model.onAppear()
        try #require(model.recentHighlights.map(\.id) == ["hl_9", "hl_8"])

        _ = try await store.editHighlight(id: "hl_9", text: "고친 글", method: .manual)

        #expect(model.recentHighlights.map(\.text) == ["고친 글", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}고친 글\u{201D}")
        #expect(store.libraryHighlight(id: "hl_9")?.text == "고친 글")
        await model.onAppear()
        #expect(libraryAPI.callCount == 1)

        store.updateHighlightPage(id: "hl_8", page: 77)

        #expect(model.recentHighlights.last?.page == 77)
        #expect(store.libraryHighlight(id: "hl_8")?.page == 77)

        try await store.deleteHighlight(id: "hl_8")

        #expect(model.recentHighlights.map(\.id) == ["hl_9"])
        #expect(store.libraryHighlight(id: "hl_8") == nil)
        #expect(libraryAPI.callCount == 1)

        // 대조군: 서버가 세는 값(책별 문장 수)은 다시 보일 때 받는다.
        await model.onAppear()

        #expect(libraryAPI.callCount == 2)
        #expect(model.readingBooks.map(\.highlightCount) == [11])
        #expect(model.recentHighlights.map(\.id) == ["hl_9"])
    }

    @Test(
        "SEO-173 서재가 bk_1·bk_2를 보임 → 다른 화면에서 bk_2 제목 고침 → 표지와 libraryBook이 \"새 제목\", bk_2 지움 → 표지 [bk_1], libraryBook(bk_2) nil, GET /library 1번. 대조군: bk_1은 그대로"
    )
    func bookChangesShowWithoutRefetch() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let store = StoreBookFixtures.store(StoreFakeBookServer())
        let libraryAPI = FakeLibraryAPI(.success(StoreBookFixtures.library))
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: libraryAPI, cache: LibraryCache(directory: directory.url), defaults: defaults)
        await model.onAppear()
        try #require(store.libraryBook(id: "bk_2")?.title == "데미안")

        _ = try await store.updateBook(id: "bk_2", title: "새 제목", author: .keep, status: nil)

        #expect(model.readingBooks.map(\.title) == ["아주 작은 습관의 힘", "새 제목"])
        #expect(store.libraryBook(id: "bk_2")?.title == "새 제목")

        try await store.deleteBook(id: "bk_2")

        #expect(model.readingBooks.map(\.id) == ["bk_1"])
        #expect(store.libraryBook(id: "bk_2") == nil)
        #expect(libraryAPI.callCount == 1)
        // 대조군
        #expect(store.libraryBook(id: "bk_1")?.title == "아주 작은 습관의 힘")
    }

    @Test(
        "SEO-173 GET /library가 도는 사이 hl_9를 \"고친 글\"로 고침 → 늦게 온 옛 본문 응답 뒤에도 최근 문장·오늘의 문장 카드가 \"고친 글\". 대조군: 고치지 않은 hl_8은 응답 글",
        .timeLimit(.minutes(1))
    )
    func editDuringLibraryLoadSurvivesLateResponse() async throws {
        let directory = TestDirectory()
        let defaults = TestDefaults()
        defer {
            directory.tearDown()
            defaults.tearDown()
        }
        let store = StoreBookFixtures.store(
            StoreFakeBookServer(), highlights: StoreFakeHighlightServer(StoreFixtures.libraryHighlights))
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let libraryAPI = HeldLibraryAPI(.success(LibraryFixtures.full()))
        let model = LibraryStoreFixtures.model(
            store: store, libraryAPI: libraryAPI, cache: LibraryCache(directory: directory.url), defaults: defaults)

        let appear = Task { await model.onAppear() }
        await libraryAPI.arrival()
        _ = try await store.editHighlight(id: "hl_9", text: "고친 글", method: .manual)
        libraryAPI.release()
        await appear.value

        #expect(model.recentHighlights.map(\.text) == ["고친 글", "새는 알에서 나오려고 투쟁한다"])
        #expect(model.todayCard?.quotedText == "\u{201C}고친 글\u{201D}")
        #expect(store.libraryHighlight(id: "hl_9")?.text == "고친 글")
    }
}
