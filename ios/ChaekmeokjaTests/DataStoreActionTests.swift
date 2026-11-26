import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `DataStore`의 해보기 받기·고치기·지우기·되살리기(SEO-159).
///
/// - 책을 지우면 그 책의 해보기도 뺀다. 다른 책의 해보기는 남는다. (위험: 부분실패)
/// - 고치기·지우기 전에 시작한 받기가 늦게 와도 고친 값·지운 해보기를 되돌리지 않는다. (위험: 동시성)
/// - 로그아웃(`clear()`)하면 해보기도 비운다. (위험: 데이터노출)
@Suite
@MainActor
struct DataStoreActionTests {
    // MARK: - 받기

    @Test(
        "MY-06 loadActions(.todo, bk_1) → action(id:)에 act_1·act_2 서버 값, GET /actions 1번. 대조군: 받지 않은 act_3·act_4는 nil, 받지 않은 store는 nil"
    )
    func loadActionsFillsStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let untouched = StoreActionFixtures.store(StoreFakeActionServer())

        let page = try await store.loadActions(status: .todo, bookId: "bk_1", cursor: nil, limit: 20)

        #expect(page.items.map(\.id) == ["act_1", "act_2"])
        #expect(server.listCalls == [.init(status: .todo, bookId: "bk_1")])
        #expect(store.action(id: "act_1")?.content == "물 한 잔 마시기")
        #expect(store.action(id: "act_1")?.status == .todo)
        #expect(store.action(id: "act_2")?.content == "책상 정리하기")

        // 대조군
        #expect(store.action(id: "act_3") == nil)
        #expect(store.action(id: "act_4") == nil)
        #expect(untouched.action(id: "act_1") == nil)
    }

    @Test("MY-07 loadAction(act_3)만 부름 → action(id: act_3) 상태 done, GET /actions/{id} 1번. 대조군: act_1은 nil")
    func loadActionFillsStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)

        let action = try await store.loadAction(id: "act_3")

        #expect(action.content == "산책 10분")
        #expect(server.detailIDs == ["act_3"])
        #expect(store.action(id: "act_3")?.status == .done)
        #expect(store.action(id: "act_3")?.content == "산책 10분")

        // 대조군
        #expect(store.action(id: "act_1") == nil)
    }

    // MARK: - 고치기

    @Test(
        "MY-06 updateAction(act_1, status: done) → action(id: act_1) 상태 done, PATCH 1번, GET 0번 더. 대조군: act_2는 todo 그대로"
    )
    func updateActionChangesStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)
        try #require(store.action(id: "act_1")?.status == .todo)
        let getsBefore = server.getCount

        let updated = try await store.updateAction(id: "act_1", content: nil, status: .done)

        #expect(updated.status == .done)
        #expect(server.updateCalls == [.init(id: "act_1", content: nil, status: .done)])
        #expect(store.action(id: "act_1")?.status == .done)
        #expect(server.getCount == getsBefore)

        // 대조군
        #expect(store.action(id: "act_2")?.status == .todo)
    }

    @Test(
        "MY-06 GET /actions가 멈춘 사이 updateAction(act_1, done) → 옛 todo 목록이 늦게 와도 action(id: act_1)은 done. 대조군: act_2는 목록 값 todo",
        .timeLimit(.minutes(1))
    )
    func lateListDoesNotUndoUpdate() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)

        server.hold(.list, call: 2)
        let loading = Task { try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20) }
        await server.arrival(.list, calls: 2)

        _ = try await store.updateAction(id: "act_1", content: nil, status: .done)
        server.release(.list, call: 2)
        let late = try await loading.value

        // 늦게 온 목록은 고치기 전 값이다.
        #expect(late.items.map(\.id).contains("act_1"))
        #expect(store.action(id: "act_1")?.status == .done)

        // 대조군
        #expect(store.action(id: "act_2")?.status == .todo)
    }

    // MARK: - 지우기와 되살리기

    @Test(
        "MY-09 deleteAction(act_2) → action(id:) nil, isActionDeleted true, restoreAction(act_2) → 다시 todo, isActionDeleted false. 대조군: act_1은 그대로"
    )
    func deleteThenRestore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)
        try #require(store.action(id: "act_2") != nil)

        try await store.deleteAction(id: "act_2")

        #expect(server.deleteIDs == ["act_2"])
        #expect(store.action(id: "act_2") == nil)
        #expect(store.isActionDeleted(id: "act_2"))
        #expect(store.action(id: "act_1")?.content == "물 한 잔 마시기")
        #expect(!store.isActionDeleted(id: "act_1"))

        let restored = try await store.restoreAction(id: "act_2")

        #expect(restored.id == "act_2")
        #expect(server.restoreIDs == ["act_2"])
        #expect(store.action(id: "act_2")?.content == "책상 정리하기")
        #expect(store.action(id: "act_2")?.status == .todo)
        #expect(!store.isActionDeleted(id: "act_2"))
    }

    @Test(
        "MY-09 GET /actions가 멈춘 사이 deleteAction(act_2) → 옛 목록이 늦게 와도 action(id: act_2) nil. 대조군: act_1은 목록 값",
        .timeLimit(.minutes(1))
    )
    func lateListDoesNotReviveDeleted() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)

        server.hold(.list, call: 2)
        let loading = Task { try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20) }
        await server.arrival(.list, calls: 2)

        try await store.deleteAction(id: "act_2")
        server.release(.list, call: 2)
        let late = try await loading.value

        #expect(late.items.map(\.id).contains("act_2"))
        #expect(store.action(id: "act_2") == nil)
        #expect(store.isActionDeleted(id: "act_2"))

        // 대조군
        #expect(store.action(id: "act_1")?.content == "물 한 잔 마시기")
    }

    // MARK: - 책 지우기

    @Test(
        "LIB-06 bk_1·bk_2의 해보기를 받은 뒤 deleteBook(bk_1) → act_1·act_2·act_3 nil. 대조군: 다른 책 bk_2의 act_4는 남음"
    )
    func deleteBookDropsItsActions() async throws {
        let server = StoreFakeActionServer()
        let books = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreActionFixtures.store(server, books: books, highlights: highlights)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.loadActions(status: .todo, bookId: "bk_1", cursor: nil, limit: 20)
        _ = try await store.loadActions(status: .done, bookId: "bk_1", cursor: nil, limit: 20)
        _ = try await store.loadActions(status: .todo, bookId: "bk_2", cursor: nil, limit: 20)
        for id in ["act_1", "act_2", "act_3", "act_4"] {
            try #require(store.action(id: id) != nil, "\(id)")
        }

        try await store.deleteBook(id: "bk_1")

        #expect(books.deleteIDs == ["bk_1"])
        for id in ["act_1", "act_2", "act_3"] {
            #expect(store.action(id: id) == nil, "\(id)")
        }

        // 대조군
        #expect(store.action(id: "act_4")?.content == "일기 쓰기")
        #expect(!store.isActionDeleted(id: "act_4"))
    }

    @Test(
        "LIB-06 deleteBook(bk_1)이 409 BOOK_HAS_OPEN_SESSION → 던지고 act_1·act_2·act_3 그대로. 대조군: 다시 지우기 204는 act_1 nil"
    )
    func deleteBookConflictKeepsActions() async throws {
        let server = StoreFakeActionServer()
        let books = StoreFakeBookServer()
        let store = StoreActionFixtures.store(server, books: books)
        _ = try await store.loadActions(status: .todo, bookId: "bk_1", cursor: nil, limit: 20)
        _ = try await store.loadActions(status: .done, bookId: "bk_1", cursor: nil, limit: 20)

        books.scriptDelete(.failure(StoreBookFixtures.openSession))
        var thrown: APIError?
        do { try await store.deleteBook(id: "bk_1") } catch let error as APIError { thrown = error }

        #expect(thrown == StoreBookFixtures.openSession)
        #expect(store.action(id: "act_1")?.content == "물 한 잔 마시기")
        #expect(store.action(id: "act_2")?.content == "책상 정리하기")
        #expect(store.action(id: "act_3")?.content == "산책 10분")

        // 대조군
        try await store.deleteBook(id: "bk_1")
        #expect(store.action(id: "act_1") == nil)
    }

    // MARK: - 로그아웃

    @Test(
        "MY-06 해보기를 받은 뒤 clear() → action(id:) 모두 nil, 지운 act_2도 isActionDeleted false. clear 전에 시작한 GET /actions가 늦게 와도 nil",
        .timeLimit(.minutes(1))
    )
    func clearEmptiesActions() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)
        try await store.deleteAction(id: "act_2")
        try #require(store.action(id: "act_1") != nil)
        try #require(store.isActionDeleted(id: "act_2"))

        server.hold(.list, call: 2)
        let loading = Task { try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20) }
        await server.arrival(.list, calls: 2)

        store.clear()

        #expect(store.action(id: "act_1") == nil)
        #expect(store.action(id: "act_4") == nil)
        #expect(!store.isActionDeleted(id: "act_2"))

        server.release(.list, call: 2)
        _ = try? await loading.value
        #expect(store.action(id: "act_1") == nil)
        #expect(store.action(id: "act_4") == nil)

        // 대조군: 비운 뒤 새로 받으면 다시 들어간다.
        _ = try await store.loadActions(status: .todo, bookId: nil, cursor: nil, limit: 20)
        #expect(store.action(id: "act_1")?.content == "물 한 잔 마시기")
    }
}
