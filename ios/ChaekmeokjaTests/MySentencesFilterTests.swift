import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MySentencesFilterTests {
    private typealias Fixtures = MySentencesFixtures
    private typealias Filter = MySentencesFilterFixtures

    /// 모든 책 첫 쪽(`hl_1`~`hl_3`)을 돌려주는 가짜.
    private func allBooksAPI() -> KeyedHighlightListAPI {
        KeyedHighlightListAPI(fallback: .success(Fixtures.page(Fixtures.highlights(from: 1, count: 3))))
    }

    @Test(
        "MY-01 V4 책 목록 highlightCount 12·9·0 → 머리 \"최근에 남긴 순, 21개\", 시트에 \"모든 책 21개\"와 책 2권(0권 책 없음), 순서는 GET /books 순서 / 책 목록 nextCursor \"b1\" → cursor=b1로 1번 더 부르고 합침"
    )
    func showsBookOptionsWithCounts() async throws {
        let books = BookPage(
            items: [
                Filter.book(Filter.bookIdA, Filter.titleA, count: 12),
                Filter.book("bk_C", "빈 책", count: 0),
                Filter.book(Filter.bookIdB, Filter.titleB, count: 9),
            ],
            nextCursor: nil
        )
        let harness = MySentencesFilterHarness(
            highlightsAPI: allBooksAPI(),
            booksAPI: FakeAllBooksAPI(.success(books))
        )

        await harness.model.onAppear()

        #expect(harness.model.header == "최근에 남긴 순, 21개")
        #expect(
            harness.model.allBooksOption
                == MySentencesModel.BookOption(bookId: nil, title: "모든 책", countText: "21개"))
        #expect(
            harness.model.bookOptions == [
                MySentencesModel.BookOption(bookId: Filter.bookIdA, title: Filter.titleA, countText: "12개"),
                MySentencesModel.BookOption(bookId: Filter.bookIdB, title: Filter.titleB, countText: "9개"),
            ])
        #expect(harness.booksAPI.cursors == [nil])

        // 책 목록이 두 쪽
        let paged = MySentencesFilterHarness(
            highlightsAPI: allBooksAPI(),
            booksAPI: FakeAllBooksAPI(
                .success(
                    BookPage(
                        items: [
                            Filter.book(Filter.bookIdB, Filter.titleB, count: 9),
                            Filter.book("bk_C", "빈 책", count: 0),
                        ],
                        nextCursor: "b1"
                    )),
                .success(
                    BookPage(items: [Filter.book(Filter.bookIdA, Filter.titleA, count: 12)], nextCursor: nil))
            )
        )

        await paged.model.onAppear()

        #expect(paged.booksAPI.cursors == [nil, "b1"])
        #expect(paged.model.header == "최근에 남긴 순, 21개")
        #expect(
            paged.model.allBooksOption
                == MySentencesModel.BookOption(bookId: nil, title: "모든 책", countText: "21개"))
        #expect(
            paged.model.bookOptions == [
                MySentencesModel.BookOption(bookId: Filter.bookIdB, title: Filter.titleB, countText: "9개"),
                MySentencesModel.BookOption(bookId: Filter.bookIdA, title: Filter.titleA, countText: "12개"),
            ])
    }

    @Test(
        "MY-01 V5 시트에서 책 A를 고름 → GET /highlights?bookId=A 첫 쪽, 칩 글자 A 제목, 머리 \"최근에 남긴 순, 12개\". 다시 \"모든 책\" → bookId 없이 첫 쪽"
    )
    func selectsOneBookAndBack() async throws {
        let api = allBooksAPI()
        let bookAItems = Filter.highlights(from: 11, count: 2, book: Fixtures.bookA)
        api.respond(bookId: Filter.bookIdA, with: .success(Fixtures.page(bookAItems)))
        let harness = MySentencesFilterHarness(highlightsAPI: api)

        await harness.model.onAppear()
        #expect(harness.model.chipTitle == "모든 책")
        harness.model.isBookSheetPresented = true

        await harness.model.selectBook(Filter.bookIdA)

        #expect(harness.model.isBookSheetPresented == false)
        #expect(
            harness.highlightsAPI.calls == [
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
                HighlightListCall(bookId: Filter.bookIdA, query: nil, cursor: nil),
            ])
        #expect(harness.model.bookId == Filter.bookIdA)
        #expect(harness.model.chipTitle == "아주 작은 습관의 힘")
        #expect(harness.model.header == "최근에 남긴 순, 12개")
        #expect(harness.model.rows.map(\.id) == ["hl_11", "hl_12"])

        // 다시 "모든 책"
        harness.model.isBookSheetPresented = true

        await harness.model.selectBook(nil)

        #expect(harness.model.isBookSheetPresented == false)
        #expect(harness.highlightsAPI.calls.count == 3)
        #expect(harness.highlightsAPI.calls.last == HighlightListCall(bookId: nil, query: nil, cursor: nil))
        #expect(harness.model.bookId == nil)
        #expect(harness.model.chipTitle == "모든 책")
        #expect(harness.model.header == "최근에 남긴 순, 21개")
        #expect(harness.model.rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
    }

    @Test("MY-01 V6 시트 \"책 제목 찾기\"에 제목 일부(대소문자 다름) → 그 책만 남음, GET /books 더 부르지 않음")
    func filtersBookOptionsByTitle() async throws {
        let books = BookPage(
            items: [
                Filter.book(Filter.bookIdA, Filter.titleA, count: 12),
                Filter.book(Filter.bookIdB, Filter.titleB, count: 9),
                Filter.book("bk_E", "Atomic Habits", count: 3),
            ],
            nextCursor: nil
        )
        let harness = MySentencesFilterHarness(
            highlightsAPI: allBooksAPI(),
            booksAPI: FakeAllBooksAPI(.success(books))
        )

        await harness.model.onAppear()
        try #require(harness.model.bookOptions.count == 3)

        harness.model.bookSearchText = "aTOMIC hab"

        #expect(
            harness.model.bookOptions == [
                MySentencesModel.BookOption(bookId: "bk_E", title: "Atomic Habits", countText: "3개")
            ])

        harness.model.bookSearchText = "데미"

        #expect(
            harness.model.bookOptions == [
                MySentencesModel.BookOption(bookId: Filter.bookIdB, title: Filter.titleB, countText: "9개")
            ])
        #expect(harness.booksAPI.cursors == [nil])
    }

    @Test("MY-01 V7 고른 책이 404 → 칩 \"모든 책\", bookId 없이 1번 더 부름")
    func fallsBackToAllBooksWhenBookIsGone() async throws {
        let api = allBooksAPI()
        api.respond(bookId: Filter.bookIdA, with: .failure(Filter.notFound))
        let harness = MySentencesFilterHarness(highlightsAPI: api)

        await harness.model.onAppear()

        await harness.model.selectBook(Filter.bookIdA)
        await harness.waitUntil { harness.highlightsAPI.callCount >= 3 && harness.model.phase == .loaded }

        #expect(
            harness.highlightsAPI.calls == [
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
                HighlightListCall(bookId: Filter.bookIdA, query: nil, cursor: nil),
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
            ])
        #expect(harness.model.bookId == nil)
        #expect(harness.model.chipTitle == "모든 책")
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(harness.model.failure == nil)
    }

    @Test("MY-01 V10 당겨서 새로 고침, 책 A·검색어 \"기억\" 상태 → bookId=A&q=기억 커서 없이 1번")
    func refreshKeepsBookAndQuery() async throws {
        let api = allBooksAPI()
        api.respond(
            bookId: Filter.bookIdA, query: "기억",
            with: .success(Fixtures.page(Filter.highlights(from: 31, count: 2, book: Fixtures.bookA), nextCursor: "c9"))
        )
        let harness = MySentencesFilterHarness(highlightsAPI: api)

        await harness.model.onAppear()
        await harness.model.selectBook(Filter.bookIdA)
        await harness.model.searchTextChanged("기억")
        try #require(harness.model.rows.map(\.id) == ["hl_31", "hl_32"])
        let before = harness.highlightsAPI.callCount

        await harness.model.refresh()

        let after = harness.highlightsAPI.calls.dropFirst(before)
        #expect(Array(after) == [HighlightListCall(bookId: Filter.bookIdA, query: "기억", cursor: nil)])
        #expect(harness.model.rows.map(\.id) == ["hl_31", "hl_32"])
    }

    @Test(
        "MY-01 V69 처음 책 목록이 빔(문장 0개) → 시트 \"모든 책 0개\", 책 없음. 뒤에 문장이 생기고 당겨서 새로 고침 → GET /books 다시, 머리 \"최근에 남긴 순, 21개\", 시트에 책 2권"
    )
    func refreshReloadsBooks() async throws {
        let api = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let harness = MySentencesFilterHarness(
            highlightsAPI: api,
            booksAPI: FakeAllBooksAPI(
                .success(BookPage(items: [Filter.book(Filter.bookIdA, Filter.titleA, count: 0)], nextCursor: nil)),
                .success(Fixtures.books)
            )
        )

        await harness.model.onAppear()

        #expect(harness.model.allBooksOption.countText == "0개")
        #expect(harness.model.bookOptions.isEmpty)

        // 되짚어 보기로 문장이 생김
        api.respond(with: .success(Fixtures.page(Fixtures.highlights(from: 1, count: 3))))

        await harness.model.refresh()

        #expect(harness.booksAPI.cursors == [nil, nil])
        #expect(harness.model.rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(harness.model.header == "최근에 남긴 순, 21개")
        #expect(
            harness.model.allBooksOption
                == MySentencesModel.BookOption(bookId: nil, title: "모든 책", countText: "21개"))
        #expect(
            harness.model.bookOptions == [
                MySentencesModel.BookOption(bookId: Filter.bookIdA, title: Filter.titleA, countText: "12개"),
                MySentencesModel.BookOption(bookId: Filter.bookIdB, title: Filter.titleB, countText: "9개"),
            ])
    }

    @Test(
        "MY-01 V70 첫 책 목록 응답이 늦게 옴(빈 목록) → 새로 고침으로 받은 책 2권이 남음. 대조군: 책 목록을 못 받은 채 칩을 누름 → GET /books 다시, 책 2권. 받은 뒤에는 더 부르지 않음"
    )
    func lateBooksResponseDoesNotOverwrite() async throws {
        let empty = BookPage(items: [], nextCursor: nil)
        let booksAPI = HeldFirstAllBooksAPI(.success(empty), .success(Fixtures.books))
        let model = MySentencesModel(
            store: DataStore(highlightsAPI: allBooksAPI(), allBooksAPI: booksAPI),
            now: { Fixtures.now },
            timeZone: Fixtures.seoul
        )

        let appear = Task { await model.onAppear() }
        let deadline = ContinuousClock.now + .seconds(5)
        while booksAPI.callCount < 1, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(5))
        }

        await model.refresh()
        #expect(model.header == "최근에 남긴 순, 21개")

        // 앞 책 목록(빈 목록)이 나중에 옴
        booksAPI.releaseFirst()
        await appear.value

        #expect(model.header == "최근에 남긴 순, 21개")
        #expect(model.bookOptions.count == 2)

        // 대조군: 책 목록을 못 받은 채 칩을 누름
        let control = MySentencesFilterHarness(
            highlightsAPI: allBooksAPI(),
            booksAPI: FakeAllBooksAPI(.failure(Fixtures.offline), .success(Fixtures.books))
        )
        await control.model.onAppear()
        #expect(control.model.header == "최근에 남긴 순")

        await control.model.openBookSheet()

        #expect(control.model.isBookSheetPresented)
        #expect(control.booksAPI.cursors == [nil, nil])
        #expect(control.model.bookOptions.count == 2)

        control.model.isBookSheetPresented = false
        await control.model.openBookSheet()

        #expect(control.booksAPI.cursors == [nil, nil])
    }

    @Test("MY-01 V67 MySentencesView(bookId: A)로 엶 → 첫 요청 bookId=A, 칩 글자 A 제목. 대조군: bookId nil → bookId 없이 첫 쪽")
    func opensFilteredByGivenBook() async throws {
        let harness = MySentencesFilterHarness(highlightsAPI: allBooksAPI(), bookId: Filter.bookIdA)

        await harness.model.onAppear()

        #expect(harness.highlightsAPI.calls == [HighlightListCall(bookId: Filter.bookIdA, query: nil, cursor: nil)])
        #expect(harness.model.bookId == Filter.bookIdA)
        #expect(harness.model.chipTitle == "아주 작은 습관의 힘")

        // 대조군: bookId nil
        let control = MySentencesFilterHarness(highlightsAPI: allBooksAPI(), bookId: nil)

        await control.model.onAppear()

        #expect(control.highlightsAPI.calls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
        #expect(control.model.bookId == nil)
        #expect(control.model.chipTitle == "모든 책")
    }

    @Test("MY-01 V60 책 A 첫 쪽 요청이 도는 중 책 B를 고름 → A 응답이 나중에 와도 화면과 칩은 B 결과. 대조군: A 응답이 먼저 오고 B를 고름 → B 결과")
    func lateBookResponseDoesNotOverwrite() async throws {
        let bookAItems = Filter.highlights(from: 11, count: 2, book: Fixtures.bookA)
        let bookBItems = Filter.highlights(from: 21, count: 3, book: Fixtures.bookB)
        let api = allBooksAPI()
        api.respond(bookId: Filter.bookIdA, with: .success(Fixtures.page(bookAItems)))
        api.respond(bookId: Filter.bookIdB, with: .success(Fixtures.page(bookBItems)))
        api.hold(bookId: Filter.bookIdA)
        let harness = MySentencesFilterHarness(highlightsAPI: api)
        await harness.model.onAppear()

        let selectA = Task { await harness.model.selectBook(Filter.bookIdA) }
        await harness.waitUntil { harness.highlightsAPI.calls.contains { $0.bookId == Filter.bookIdA } }
        try #require(harness.highlightsAPI.calls.contains { $0.bookId == Filter.bookIdA })

        let selectB = Task { await harness.model.selectBook(Filter.bookIdB) }
        await harness.waitUntil { harness.model.rows.map(\.id) == bookBItems.map(\.id) }

        // A 응답이 나중에 옴
        harness.highlightsAPI.release(bookId: Filter.bookIdA)
        await selectA.value
        await selectB.value

        #expect(harness.model.rows.map(\.id) == ["hl_21", "hl_22", "hl_23"])
        #expect(harness.model.bookId == Filter.bookIdB)
        #expect(harness.model.chipTitle == "데미안")
        #expect(harness.model.header == "최근에 남긴 순, 9개")

        // 대조군: A 응답이 먼저 오고 B를 고름
        let controlAPI = allBooksAPI()
        controlAPI.respond(bookId: Filter.bookIdA, with: .success(Fixtures.page(bookAItems)))
        controlAPI.respond(bookId: Filter.bookIdB, with: .success(Fixtures.page(bookBItems)))
        let control = MySentencesFilterHarness(highlightsAPI: controlAPI)
        await control.model.onAppear()

        await control.model.selectBook(Filter.bookIdA)
        #expect(control.model.rows.map(\.id) == ["hl_11", "hl_12"])
        await control.model.selectBook(Filter.bookIdB)

        #expect(control.model.rows.map(\.id) == ["hl_21", "hl_22", "hl_23"])
        #expect(control.model.chipTitle == "데미안")
    }

    @Test("MY-02 V11 \"기\" 입력, 0.1초 뒤 \"기억\" 입력, 0.3초 지남 → q=기억 1번, q=기 0번")
    func debouncesSearchInput() async throws {
        // 0.1초·0.3초를 같은 비율로 늘린다(느린 CI에서도 사이가 남게).
        let delay = Duration.milliseconds(600)
        let gap = Duration.milliseconds(200)
        let harness = MySentencesFilterHarness(highlightsAPI: allBooksAPI(), searchDelay: delay)
        await harness.model.onAppear()

        let first = Task { await harness.model.searchTextChanged("기") }
        try await Task.sleep(for: gap)
        await harness.model.searchTextChanged("기억")
        await first.value

        // 앞 기다림이 늦게 불리지 않는지 한 번 더 기다린다.
        try await Task.sleep(for: delay)

        let queries = harness.highlightsAPI.calls.compactMap(\.query)
        #expect(queries.filter { $0 == "기억" }.count == 1)
        #expect(queries.filter { $0 == "기" }.count == 0)
        #expect(harness.highlightsAPI.calls.last == HighlightListCall(bookId: nil, query: "기억", cursor: nil))
        #expect(harness.model.searchText == "기억")
    }

    @Test(
        "MY-02 V12 q=기 요청이 도는 중 q=기억 요청 → q=기 응답이 나중에 와도 화면은 q=기억 결과 / 대조군: 앞 요청이 취소됨",
        .timeLimit(.minutes(1))
    )
    func lateSearchResponseDoesNotOverwrite() async throws {
        let shortItems = Fixtures.highlights(from: 41, count: 4)
        let longItems = Fixtures.highlights(from: 51, count: 1)
        let api = allBooksAPI()
        api.respond(query: "기", with: .success(Fixtures.page(shortItems)))
        api.respond(query: "기억", with: .success(Fixtures.page(longItems)))
        api.hold(query: "기")
        let harness = MySentencesFilterHarness(highlightsAPI: api)
        await harness.model.onAppear()

        let first = Task { await harness.model.searchTextChanged("기") }
        // 시계로 기다리지 않는다. q=기 요청이 가짜에 올 때까지, q=기억 요청이 끝날 때까지 기다린다.
        await harness.highlightsAPI.arrival(query: "기")
        try #require(harness.highlightsAPI.calls.contains { $0.query == "기" })

        let second = Task { await harness.model.searchTextChanged("기억") }
        await second.value
        #expect(harness.model.rows.map(\.id) == longItems.map(\.id))

        // q=기 응답이 나중에 옴
        harness.highlightsAPI.release(query: "기")
        await first.value

        #expect(harness.model.rows.map(\.id) == ["hl_51"])
        #expect(harness.model.searchText == "기억")
        #expect(harness.model.header == "검색 결과")

        // 대조군: 앞 요청이 취소됨
        #expect(harness.highlightsAPI.cancelledCalls == [HighlightListCall(bookId: nil, query: "기", cursor: nil)])
    }

    @Test("MY-02 V13 \"  기억  \" → q=기억 / 공백만 → q 없이 첫 쪽")
    func trimsSearchText() async throws {
        let harness = MySentencesFilterHarness(highlightsAPI: allBooksAPI())
        await harness.model.onAppear()

        await harness.model.searchTextChanged("  기억  ")

        #expect(harness.highlightsAPI.calls.last == HighlightListCall(bookId: nil, query: "기억", cursor: nil))

        await harness.model.searchTextChanged("   ")

        #expect(
            harness.highlightsAPI.calls == [
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
                HighlightListCall(bookId: nil, query: "기억", cursor: nil),
                HighlightListCall(bookId: nil, query: nil, cursor: nil),
            ])
    }

    @Test("MY-02 V14 검색 결과 빔 → \"찾는 문장이 없어요\" / 검색 중 머리 \"검색 결과\" / 422 → 검색 칸 아래 입력한 내용을 확인해 주세요")
    func showsSearchEmptyHeaderAndError() async throws {
        let api = allBooksAPI()
        api.respond(query: "없는낱말", with: .success(Fixtures.page([])))
        api.respond(query: "기억", with: .success(Fixtures.page(Fixtures.highlights(from: 61, count: 2))))
        api.respond(query: "아주긴검색어", with: .failure(Filter.searchTooLong))
        let harness = MySentencesFilterHarness(highlightsAPI: api)
        await harness.model.onAppear()

        // 검색 결과 빔
        await harness.model.searchTextChanged("없는낱말")

        #expect(harness.model.rows.isEmpty)
        #expect(
            harness.model.emptyState == MySentencesModel.Message(title: "찾는 문장이 없어요", detail: "다른 낱말로 찾아 보세요"))
        #expect(harness.model.header == "검색 결과")
        #expect(harness.model.searchError == nil)

        // 검색 중 머리
        await harness.model.searchTextChanged("기억")

        #expect(harness.model.rows.map(\.id) == ["hl_61", "hl_62"])
        #expect(harness.model.header == "검색 결과")
        #expect(harness.model.emptyState == nil)

        // 422
        await harness.model.searchTextChanged("아주긴검색어")

        #expect(harness.highlightsAPI.calls.last == HighlightListCall(bookId: nil, query: "아주긴검색어", cursor: nil))
        #expect(harness.model.searchError == "입력한 내용을 확인해 주세요")
    }
}
