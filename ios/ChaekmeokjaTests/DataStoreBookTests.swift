import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `DataStore`의 책 받기·고치기·지우기(SEO-158).
///
/// - 책을 지우면 응답 뒤 한 메서드 안에서 그 책의 문장도 뺀다. (위험: 부분실패)
/// - 고치기·지우기 전에 시작한 받기가 늦게 와도 고친 값·지운 책을 되돌리지 않는다. (위험: 동시성)
/// - 로그아웃(`clear()`)하면 책도 비운다. (위험: 데이터노출)
@Suite
@MainActor
struct DataStoreBookTests {
    // MARK: - 받기

    @Test(
        "LIB-03 loadBooks(.reading)·loadAllBooks → book(id:)에 서버 값, GET /books?status=reading 1번. 대조군: 받지 않은 store는 nil"
    )
    func loadBooksFillsStore() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        let untouched = StoreBookFixtures.store(StoreFakeBookServer())

        let reading = try await store.loadBooks(status: .reading, cursor: nil, limit: 20)

        #expect(reading.items.map(\.id) == ["bk_1", "bk_2"])
        #expect(server.listStatuses == [.reading])
        #expect(store.book(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(store.book(id: "bk_2")?.author == "헤르만 헤세")
        #expect(store.book(id: "bk_3") == nil)

        let all = try await store.loadAllBooks(cursor: nil)

        #expect(all.items.map(\.id) == ["bk_1", "bk_2", "bk_3"])
        #expect(server.callCount(.all) == 1)
        #expect(store.book(id: "bk_3")?.title == "어린 왕자")

        // 대조군
        #expect(untouched.book(id: "bk_1") == nil)
    }

    @Test(
        "LIB-04 loadBook(bk_1)만 부름 → bookDetail(id:) 상태 reading, book(id:)도 상세 값(제목·저자·문장 수 3). 대조군: 받지 않은 bk_2는 둘 다 nil"
    )
    func loadBookFillsListShapeToo() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)

        let detail = try await store.loadBook(id: "bk_1")

        #expect(detail.title == "아주 작은 습관의 힘")
        #expect(server.detailIDs == ["bk_1"])
        #expect(store.bookDetail(id: "bk_1")?.status == .reading)
        #expect(store.book(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(store.book(id: "bk_1")?.author == "제임스 클리어")
        #expect(store.book(id: "bk_1")?.highlightCount == 3)

        // 대조군
        #expect(store.bookDetail(id: "bk_2") == nil)
        #expect(store.book(id: "bk_2") == nil)
    }

    @Test(
        "LIB-04 받아 둔 bk_1의 GET /books/{id}가 404 → 던지고 book(id:)·bookDetail(id:) nil, hl_1~hl_3 nil. 대조군: bk_2와 hl_4는 남음"
    )
    func loadBookNotFoundDropsBookAndItsHighlights() async throws {
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights)
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        try #require(store.highlight(id: "hl_1")?.text == "문장 1")

        server.scriptDetail(.failure(StoreBookFixtures.notFound))
        var thrown: APIError?
        do { _ = try await store.loadBook(id: "bk_1") } catch let error as APIError { thrown = error }
        #expect(thrown == StoreBookFixtures.notFound)

        #expect(store.book(id: "bk_1") == nil)
        #expect(store.bookDetail(id: "bk_1") == nil)
        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id) == nil, "\(id)")
        }

        // 대조군
        #expect(store.book(id: "bk_2")?.title == "데미안")
        #expect(store.highlight(id: "hl_4")?.text == "문장 4")
    }

    // MARK: - 고치기

    @Test(
        "LIB-05 updateBook(bk_1, 제목 \"새 제목\", 저자 지움) → bookDetail·book(id:) 제목 \"새 제목\"·저자 nil, hl_1~hl_3 book.title \"새 제목\", GET 0번 더. 대조군: bk_2·hl_4는 그대로"
    )
    func updateBookChangesBookAndItsHighlights() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let getsBefore = server.getCount

        let updated = try await store.updateBook(id: "bk_1", title: "새 제목", author: .clear, status: nil)

        #expect(updated.title == "새 제목")
        #expect(server.updateCalls == [.init(id: "bk_1", title: "새 제목", author: .clear, status: nil)])
        #expect(store.bookDetail(id: "bk_1")?.title == "새 제목")
        #expect(store.bookDetail(id: "bk_1")?.author == nil)
        #expect(store.book(id: "bk_1")?.title == "새 제목")
        #expect(store.book(id: "bk_1")?.author == nil)
        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id)?.book?.title == "새 제목", "\(id)")
        }
        #expect(server.getCount == getsBefore)

        // 대조군
        #expect(store.book(id: "bk_2")?.title == "데미안")
        #expect(store.highlight(id: "hl_4")?.book?.title == "데미안")
    }

    @Test("LIB-05 updateBook이 409 BOOK_DUPLICATE → 던지고 bk_1 제목·hl_1 책 제목 그대로. 대조군: 다음 updateBook 200은 바뀜")
    func updateBookFailureChangesNothing() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)

        server.scriptUpdate(.failure(StoreBookFixtures.duplicate))
        var thrown: APIError?
        do {
            _ = try await store.updateBook(id: "bk_1", title: "데미안", author: .keep, status: nil)
        } catch let error as APIError {
            thrown = error
        }
        #expect(thrown == StoreBookFixtures.duplicate)

        #expect(store.bookDetail(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(store.book(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(store.highlight(id: "hl_1")?.book?.title == "아주 작은 습관의 힘")

        // 대조군
        _ = try await store.updateBook(id: "bk_1", title: "새 제목", author: .keep, status: nil)
        #expect(store.bookDetail(id: "bk_1")?.title == "새 제목")
    }

    @Test(
        "LIB-05 PATCH 응답 전에 시작한 GET /books?status가 옛 제목으로 먼저 옴 → PATCH 응답 뒤 book(id:) \"새 제목\"이 남음. 대조군: PATCH 뒤에 시작한 GET의 새 제목은 남음",
        .timeLimit(.minutes(1))
    )
    func updateWinsOverListThatArrivedFirst() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        server.hold(.update, call: 1)

        let update = Task { try await store.updateBook(id: "bk_1", title: "새 제목", author: .keep, status: nil) }
        await server.arrival(.update, calls: 1)
        server.scriptList(.success(StoreBookFixtures.oldReadingPage))
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        #expect(store.book(id: "bk_1")?.title == "아주 작은 습관의 힘")

        server.release(.update, call: 1)
        _ = try await update.value

        #expect(store.book(id: "bk_1")?.title == "새 제목")
        #expect(store.bookDetail(id: "bk_1")?.title == "새 제목")

        // 대조군: PATCH 응답 뒤에 시작한 GET은 서버 값을 따른다.
        server.setServerTitle(id: "bk_1", "다른 기기에서 고친 제목")
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        #expect(store.book(id: "bk_1")?.title == "다른 기기에서 고친 제목")
    }

    @Test(
        "LIB-05 PATCH 응답 전에 시작한 GET /books/{id}가 PATCH 응답 뒤에 옛 제목으로 옴 → bookDetail(id:)·book(id:) \"새 제목\"이 남음. 대조군: PATCH 뒤에 시작한 GET의 새 제목은 남음",
        .timeLimit(.minutes(1))
    )
    func updateWinsOverDetailThatArrivedLate() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBook(id: "bk_1")
        server.hold(.detail, call: 2)

        let late = Task { try? await store.loadBook(id: "bk_1") }
        await server.arrival(.detail, calls: 2)
        _ = try await store.updateBook(id: "bk_1", title: "새 제목", author: .keep, status: nil)
        server.release(.detail, call: 2)
        _ = await late.value

        #expect(store.bookDetail(id: "bk_1")?.title == "새 제목")
        #expect(store.book(id: "bk_1")?.title == "새 제목")

        // 대조군: PATCH 응답 뒤에 시작한 GET은 서버 값을 따른다.
        server.setServerTitle(id: "bk_1", "다른 기기에서 고친 제목")
        _ = try await store.loadBook(id: "bk_1")
        #expect(store.bookDetail(id: "bk_1")?.title == "다른 기기에서 고친 제목")
    }

    // MARK: - 지우기

    @Test(
        "LIB-06 deleteBook(bk_1) 204 → 돌아온 즉시 book(id:)·bookDetail(id:) nil, isBookDeleted, hl_1~hl_3 nil·isHighlightDeleted. 대조군: bk_2·hl_4는 남고 지운 것으로 보지 않음"
    )
    func deleteBookDropsBookAndItsHighlights() async throws {
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights)
        _ = try await store.loadBooks(status: .reading, cursor: nil, limit: nil)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.loadHighlight(id: "hl_2")
        #expect(!store.isBookDeleted(id: "bk_1"))

        try await store.deleteBook(id: "bk_1")

        #expect(server.deleteIDs == ["bk_1"])
        #expect(store.book(id: "bk_1") == nil)
        #expect(store.bookDetail(id: "bk_1") == nil)
        #expect(store.isBookDeleted(id: "bk_1"))
        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id) == nil, "\(id)")
            #expect(store.isHighlightDeleted(id: id), "\(id)")
        }
        #expect(store.highlightDetail(id: "hl_2") == nil)
        // 문장은 책 서버 DELETE 하나로 빠진다. 문장 DELETE를 따로 보내지 않는다.
        #expect(highlights.deleteIDs.isEmpty)

        // 대조군
        #expect(store.book(id: "bk_2")?.title == "데미안")
        #expect(!store.isBookDeleted(id: "bk_2"))
        #expect(store.highlight(id: "hl_4")?.text == "문장 4")
        #expect(!store.isHighlightDeleted(id: "hl_4"))
    }

    @Test("LIB-06 deleteBook(bk_1)이 404 → 204처럼 bk_1과 hl_1~hl_3을 뺌. 대조군: hl_4는 남음")
    func deleteBookNotFoundActsLikeDeleted() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)

        server.scriptDelete(.failure(StoreBookFixtures.notFound))
        // 404를 던지는지는 정하지 않았다. 던져도 빼야 한다.
        try? await store.deleteBook(id: "bk_1")

        #expect(store.bookDetail(id: "bk_1") == nil)
        #expect(store.isBookDeleted(id: "bk_1"))
        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id) == nil, "\(id)")
        }

        // 대조군
        #expect(store.highlight(id: "hl_4")?.text == "문장 4")
    }

    @Test(
        "LIB-06 deleteBook(bk_1)이 409 BOOK_HAS_OPEN_SESSION → 던지고 아무것도 빼지 않음(bk_1, hl_1~hl_3 남음). 대조군: 다음 deleteBook 204는 뺌"
    )
    func deleteBookConflictKeepsEverything() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBook(id: "bk_1")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)

        server.scriptDelete(.failure(StoreBookFixtures.openSession))
        var thrown: APIError?
        do { try await store.deleteBook(id: "bk_1") } catch let error as APIError { thrown = error }
        #expect(thrown == StoreBookFixtures.openSession)

        #expect(store.bookDetail(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(store.book(id: "bk_1")?.title == "아주 작은 습관의 힘")
        #expect(!store.isBookDeleted(id: "bk_1"))
        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id) != nil, "\(id)")
            #expect(!store.isHighlightDeleted(id: id), "\(id)")
        }

        // 대조군
        try await store.deleteBook(id: "bk_1")
        #expect(store.isBookDeleted(id: "bk_1"))
        #expect(store.highlight(id: "hl_1") == nil)
    }

    @Test(
        "LIB-06 DELETE 전에 시작한 GET /books?status가 bk_1을 담아 지운 뒤에 옴 → book(id: bk_1) nil, isBookDeleted. 대조군: 같은 응답의 bk_2는 넣음",
        .timeLimit(.minutes(1))
    )
    func lateBookListDoesNotRestoreDeletedBook() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        _ = try await store.loadBook(id: "bk_1")
        server.hold(.list, call: 1)

        let late = Task { try? await store.loadBooks(status: .reading, cursor: nil, limit: nil) }
        await server.arrival(.list, calls: 1)
        try await store.deleteBook(id: "bk_1")
        server.release(.list, call: 1)
        let page = await late.value

        // 늦은 응답은 옛 서버 상태(bk_1 포함)로 만들어졌다.
        #expect(page?.items.map(\.id) == ["bk_1", "bk_2"])
        #expect(store.book(id: "bk_1") == nil)
        #expect(store.isBookDeleted(id: "bk_1"))

        // 대조군
        #expect(store.book(id: "bk_2")?.title == "데미안")
    }

    @Test(
        "LIB-06 DELETE 전에 시작한 GET /highlights가 bk_1 문장을 담아 지운 뒤에 옴 → hl_1~hl_3 nil. 대조군: 같은 응답의 hl_4는 넣음",
        .timeLimit(.minutes(1))
    )
    func lateHighlightListDoesNotRestoreDeletedBookHighlights() async throws {
        let server = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreBookFixtures.store(server, highlights: highlights)
        _ = try await store.loadBook(id: "bk_1")
        highlights.hold(.list, call: 1)

        let late = Task { try? await store.loadHighlights(bookId: nil, query: nil, cursor: nil) }
        await highlights.arrival(.list, calls: 1)
        try await store.deleteBook(id: "bk_1")
        highlights.release(.list, call: 1)
        _ = await late.value

        for id in ["hl_1", "hl_2", "hl_3"] {
            #expect(store.highlight(id: id) == nil, "\(id)")
        }

        // 대조군
        #expect(store.highlight(id: "hl_4")?.text == "문장 4")
    }

    // MARK: - 로그아웃 (위험: 데이터노출)

    @Test("SET-04 책을 받은 store.clear() → book(id:)·bookDetail(id:) nil. 대조군: clear를 부르지 않은 다른 store는 그대로")
    func clearEmptiesBooks() async throws {
        let store = StoreBookFixtures.store(StoreFakeBookServer())
        let other = StoreBookFixtures.store(StoreFakeBookServer())
        for target in [store, other] {
            _ = try await target.loadAllBooks(cursor: nil)
            _ = try await target.loadBook(id: "bk_1")
        }

        store.clear()

        for id in ["bk_1", "bk_2", "bk_3"] {
            #expect(store.book(id: id) == nil, "\(id)")
        }
        #expect(store.bookDetail(id: "bk_1") == nil)

        // 대조군
        #expect(other.book(id: "bk_3")?.title == "어린 왕자")
        #expect(other.bookDetail(id: "bk_1")?.title == "아주 작은 습관의 힘")
    }

    @Test(
        "SET-04 clear() 전에 시작한 GET /books/{id}가 clear() 뒤에 옴 → book(id:)·bookDetail(id:) nil. 대조군: clear() 뒤에 시작한 GET은 넣음",
        .timeLimit(.minutes(1))
    )
    func detailStartedBeforeClearIsDropped() async throws {
        let server = StoreFakeBookServer()
        let store = StoreBookFixtures.store(server)
        server.hold(.detail, call: 1)

        let late = Task { try? await store.loadBook(id: "bk_1") }
        await server.arrival(.detail, calls: 1)
        store.clear()
        server.release(.detail, call: 1)
        _ = await late.value

        #expect(server.callCount(.detail) == 1)
        #expect(store.book(id: "bk_1") == nil)
        #expect(store.bookDetail(id: "bk_1") == nil)

        // 대조군
        _ = try await store.loadBook(id: "bk_1")
        #expect(store.bookDetail(id: "bk_1")?.title == "아주 작은 습관의 힘")
    }
}
