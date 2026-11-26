import APIClient
import Foundation
import Observation
import Synchronization
import Testing

@testable import Chaekmeokja

/// `DataStore`의 문장 동작(SEO-157): 받은 값 넣기, 고치기, 지우기, 늦은 응답.
@Suite
@MainActor
struct DataStoreHighlightTests {
    // MARK: - 받기

    @Test("MY-01 GET /highlights 4개를 받음 → highlight(id:)가 그 글. 대조군: 받지 않은 hl_99 → nil")
    func loadHighlightsFillsStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        #expect(store.highlight(id: "hl_2") == nil)

        let page = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)

        #expect(page.items.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")
        #expect(store.highlight(id: "hl_4")?.book?.id == "bk_2")
        #expect(store.highlight(id: "hl_99") == nil)
        #expect(server.listCalls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
    }

    @Test(
        "MY-03 GET /highlights/{id}가 404 → 던지고 highlight(id:)·highlightDetail(id:) nil. 대조군: 500 → 던지고 받아 둔 글 그대로"
    )
    func loadHighlightNotFoundRemoves() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.loadHighlight(id: "hl_2")
        _ = try await store.loadHighlight(id: "hl_3")
        try #require(store.highlightDetail(id: "hl_2")?.text == "문장 2")

        server.scriptDetail(.failure(StoreFixtures.notFound), .failure(StoreFixtures.serverError))

        await #expect(throws: APIError.self) { try await store.loadHighlight(id: "hl_2") }
        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)

        // 대조군: 500은 지운 것이 아니다.
        await #expect(throws: APIError.self) { try await store.loadHighlight(id: "hl_3") }
        #expect(store.highlight(id: "hl_3")?.text == "문장 3")
        #expect(store.highlightDetail(id: "hl_3")?.text == "문장 3")
    }

    // MARK: - 고치기

    @Test(
        "MY-05 editHighlight(hl_2, \"고친 글\") → PATCH 1번(manual), highlight(id:)·highlightDetail(id:) \"고친 글\", GET 0번 더. 대조군: PATCH 500 → 던지고 \"문장 3\" 그대로"
    )
    func editUpdatesFromResponse() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let listsBefore = server.callCount(.list)
        let detailsBefore = server.callCount(.detail)

        let edited = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)

        #expect(edited.text == "고친 글")
        #expect(server.editCalls == [.init(id: "hl_2", text: "고친 글", method: .manual)])
        #expect(store.highlight(id: "hl_2")?.text == "고친 글")
        #expect(store.highlightDetail(id: "hl_2")?.text == "고친 글")
        #expect(store.highlight(id: "hl_1")?.text == "문장 1")
        #expect(server.callCount(.list) == listsBefore)
        #expect(server.callCount(.detail) == detailsBefore)

        // 대조군: 실패한 PATCH는 아무것도 바꾸지 않는다.
        server.scriptEdit(.failure(StoreFixtures.serverError))
        await #expect(throws: APIError.self) {
            try await store.editHighlight(id: "hl_3", text: "안 된 글", method: .manual)
        }
        #expect(store.highlight(id: "hl_3")?.text == "문장 3")
    }

    @Test("MY-05 highlight(id:)를 읽는 관찰이 있음 → editHighlight 뒤 onChange가 불림(@Observable)")
    func storeIsObservable() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        let changed = ChangeFlag()

        withObservationTracking {
            _ = store.highlight(id: "hl_2")?.text
        } onChange: {
            changed.set()
        }
        #expect(!changed.value)

        _ = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)

        #expect(changed.value)
    }

    // MARK: - 지우기

    @Test(
        "MY-04 deleteHighlight가 204 / 404 → highlight(id:) nil, bk_1 문장 수 오래됨. 대조군: bk_2는 오래되지 않음, DELETE 500 → 던지고 그대로, 오래되지 않음"
    )
    func deleteRemovesAndMarksCountStale() async throws {
        for result in [Result<Void, APIError>.success(()), .failure(StoreFixtures.notFound)] {
            let server = StoreFakeHighlightServer(StoreFixtures.highlights)
            let store = StoreFixtures.store(server)
            _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
            _ = try await store.loadHighlight(id: "hl_2")
            try #require(!store.isHighlightCountStale(bookId: "bk_1"))
            server.scriptDelete(result)

            try await store.deleteHighlight(id: "hl_2")

            #expect(server.deleteIDs == ["hl_2"])
            #expect(store.highlight(id: "hl_2") == nil)
            #expect(store.highlightDetail(id: "hl_2") == nil)
            #expect(store.highlight(id: "hl_1")?.text == "문장 1")
            #expect(store.isHighlightCountStale(bookId: "bk_1"))
            #expect(!store.isHighlightCountStale(bookId: "bk_2"))
        }

        // 대조군: 500이면 지워지지 않았다.
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        server.scriptDelete(.failure(StoreFixtures.serverError))

        await #expect(throws: APIError.self) { try await store.deleteHighlight(id: "hl_2") }

        #expect(store.highlight(id: "hl_2")?.text == "문장 2")
        #expect(!store.isHighlightCountStale(bookId: "bk_1"))
    }

    // MARK: - 늦은 응답

    @Test(
        "MY-03 GET /highlights/{id} 둘이 겹침: 먼저 시작한 것(\"먼저 시작한 응답\")이 늦게 옴 → \"나중 시작한 응답\"이 남음. 대조군: 차례로 온 두 응답 → 둘째 값",
        .timeLimit(.minutes(1))
    )
    func lateDetailDoesNotOverwrite() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        server.scriptDetail(
            .success(StoreFixtures.detail(id: "hl_2", text: "먼저 시작한 응답")),
            .success(StoreFixtures.detail(id: "hl_2", text: "나중 시작한 응답")))
        server.hold(.detail, call: 1)

        let late = Task { try? await store.loadHighlight(id: "hl_2") }
        await server.arrival(.detail, calls: 1)
        let newer = try await store.loadHighlight(id: "hl_2")
        #expect(newer.text == "나중 시작한 응답")
        #expect(store.highlightDetail(id: "hl_2")?.text == "나중 시작한 응답")

        server.release(.detail, call: 1)
        _ = await late.value

        #expect(server.callCount(.detail) == 2)
        #expect(store.highlightDetail(id: "hl_2")?.text == "나중 시작한 응답")

        // 대조군: 겹치지 않고 차례로 오면 둘째 값이 남는다.
        let inOrderServer = StoreFakeHighlightServer(StoreFixtures.highlights)
        let inOrder = StoreFixtures.store(inOrderServer)
        inOrderServer.scriptDetail(
            .success(StoreFixtures.detail(id: "hl_2", text: "첫째 응답")),
            .success(StoreFixtures.detail(id: "hl_2", text: "둘째 응답")))

        _ = try await inOrder.loadHighlight(id: "hl_2")
        #expect(inOrder.highlightDetail(id: "hl_2")?.text == "첫째 응답")
        _ = try await inOrder.loadHighlight(id: "hl_2")
        #expect(inOrder.highlightDetail(id: "hl_2")?.text == "둘째 응답")
    }

    @Test(
        "MY-05 PATCH 전에 시작한 GET /highlights(옛 \"문장 2\")가 PATCH 뒤에 옴 → \"고친 글\" 그대로. 대조군: PATCH 뒤에 시작한 GET의 새 글은 남음",
        .timeLimit(.minutes(1))
    )
    func lateListDoesNotOverwriteEdit() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        server.hold(.list, call: 2)

        let late = Task { try? await store.loadHighlights(bookId: nil, query: nil, cursor: nil) }
        await server.arrival(.list, calls: 2)
        _ = try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual)
        #expect(store.highlight(id: "hl_2")?.text == "고친 글")

        server.release(.list, call: 2)
        _ = await late.value

        #expect(store.highlight(id: "hl_2")?.text == "고친 글")
        #expect(store.highlightDetail(id: "hl_2")?.text == "고친 글")

        // 대조군: 고친 뒤에 시작한 GET은 마지막 요청이라 그 값이 남는다.
        server.setServerText(id: "hl_2", "다른 기기에서 고친 글")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_2")?.text == "다른 기기에서 고친 글")
    }

    @Test(
        "MY-04 DELETE 전에 시작한 GET /highlights/{id}가 지운 뒤에 옴 → highlight(id:)·highlightDetail(id:) nil. 대조군: 지우지 않으면 그 GET이 넣는다",
        .timeLimit(.minutes(1))
    )
    func lateDetailDoesNotRestoreDeleted() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        server.hold(.detail, call: 1)

        let late = Task { try? await store.loadHighlight(id: "hl_2") }
        await server.arrival(.detail, calls: 1)
        try await store.deleteHighlight(id: "hl_2")
        server.release(.detail, call: 1)
        _ = await late.value

        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)

        // 대조군: 지우지 않은 문장은 같은 GET이 넣는다.
        _ = try await store.loadHighlight(id: "hl_3")
        #expect(store.highlightDetail(id: "hl_3")?.text == "문장 3")
    }
}

/// 관찰의 onChange가 불렸는지. onChange는 어느 스레드에서나 불린다.
private final class ChangeFlag: Sendable {
    private let state = Mutex(false)

    var value: Bool { state.withLock { $0 } }

    func set() {
        state.withLock { $0 = true }
    }
}
