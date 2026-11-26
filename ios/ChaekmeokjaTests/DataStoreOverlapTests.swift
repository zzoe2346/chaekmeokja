import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `DataStore`에서 요청이 겹칠 때(SEO-157).
///
/// - 고치기·지우기를 보낸 사이 나중에 시작한 받기가 옛 값으로 먼저 와도, 뒤에 온 고치기·지우기 응답이 남는다. (위험: 동시성)
/// - 로그아웃(`clear()`) 전에 시작한 요청이 뒤에 와도 문장을 넣지 않는다. (위험: 데이터노출)
@Suite
@MainActor
struct DataStoreOverlapTests {
    /// 고치기·지우기 전 서버 글 그대로인 목록(옛 값).
    private static let oldPage = HighlightPage(items: StoreFixtures.highlights, nextCursor: nil)

    // MARK: - 고치기·지우기 사이에 먼저 온 받기 (위험: 동시성)

    @Test(
        "MY-05 PATCH 응답 전에 시작한 GET /highlights가 옛 \"문장 2\"로 먼저 옴 → PATCH 응답 뒤 \"고친 글\"이 남음. 대조군: PATCH 응답 뒤에 시작한 GET의 새 글은 남음",
        .timeLimit(.minutes(1))
    )
    func editWinsOverListThatArrivedFirst() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        server.hold(.edit, call: 1)

        let edit = Task { try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual) }
        await server.arrival(.edit, calls: 1)
        server.scriptList(.success(Self.oldPage))
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")

        server.release(.edit, call: 1)
        let edited = try await edit.value

        #expect(edited.text == "고친 글")
        #expect(store.highlight(id: "hl_2")?.text == "고친 글")
        #expect(store.highlightDetail(id: "hl_2")?.text == "고친 글")

        // 대조군: PATCH 응답 뒤에 시작한 GET은 서버 값을 따른다.
        server.setServerText(id: "hl_2", "다른 기기에서 고친 글")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_2")?.text == "다른 기기에서 고친 글")
    }

    @Test(
        "MY-05 PATCH 응답 전에 시작한 GET /highlights/{id}가 옛 \"문장 2\"로 먼저 옴 → PATCH 응답 뒤 \"고친 글\"이 남음. 대조군: PATCH 응답 뒤에 시작한 GET의 새 글은 남음",
        .timeLimit(.minutes(1))
    )
    func editWinsOverDetailThatArrivedFirst() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_2")
        server.hold(.edit, call: 1)

        let edit = Task { try await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual) }
        await server.arrival(.edit, calls: 1)
        server.scriptDetail(.success(StoreFixtures.detail(id: "hl_2", text: "문장 2")))
        _ = try await store.loadHighlight(id: "hl_2")
        #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2")

        server.release(.edit, call: 1)
        _ = try await edit.value

        #expect(store.highlight(id: "hl_2")?.text == "고친 글")
        #expect(store.highlightDetail(id: "hl_2")?.text == "고친 글")

        // 대조군: PATCH 응답 뒤에 시작한 GET은 서버 값을 따른다.
        server.setServerText(id: "hl_2", "다른 기기에서 고친 글")
        _ = try await store.loadHighlight(id: "hl_2")
        #expect(store.highlightDetail(id: "hl_2")?.text == "다른 기기에서 고친 글")
    }

    @Test(
        "MY-04 DELETE 응답 전에 시작한 GET /highlights가 옛 hl_2를 담아 먼저 옴 → DELETE 204 뒤 highlight(id:) nil, bk_1 문장 수 오래됨. 대조군: DELETE 뒤에 시작한 GET의 hl_1 새 글은 남음",
        .timeLimit(.minutes(1))
    )
    func deleteWinsOverListThatArrivedFirst() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        server.hold(.delete, call: 1)

        let delete = Task { try await store.deleteHighlight(id: "hl_2") }
        await server.arrival(.delete, calls: 1)
        server.scriptList(.success(Self.oldPage))
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")

        server.release(.delete, call: 1)
        try await delete.value

        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)
        #expect(store.isHighlightCountStale(bookId: "bk_1"))
        #expect(!store.isHighlightCountStale(bookId: "bk_2"))

        // 대조군: DELETE 뒤에 시작한 GET은 서버 값을 따른다.
        server.setServerText(id: "hl_1", "다른 기기에서 고친 글")
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_1")?.text == "다른 기기에서 고친 글")
        #expect(store.highlight(id: "hl_2") == nil)
    }

    @Test(
        "MY-04 DELETE 응답 전에 시작한 GET /highlights/{id}가 옛 hl_2로 먼저 옴 → DELETE 204 뒤 highlight(id:)·highlightDetail(id:) nil, bk_1 문장 수 오래됨. 대조군: DELETE 뒤에 시작한 hl_3 GET은 넣음",
        .timeLimit(.minutes(1))
    )
    func deleteWinsOverDetailThatArrivedFirst() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_2")
        server.hold(.delete, call: 1)

        let delete = Task { try await store.deleteHighlight(id: "hl_2") }
        await server.arrival(.delete, calls: 1)
        server.scriptDetail(.success(StoreFixtures.detail(id: "hl_2", text: "문장 2")))
        _ = try await store.loadHighlight(id: "hl_2")
        #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2")

        server.release(.delete, call: 1)
        try await delete.value

        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)
        #expect(store.isHighlightCountStale(bookId: "bk_1"))

        // 대조군: DELETE 뒤에 시작한 GET은 서버 값을 따른다.
        _ = try await store.loadHighlight(id: "hl_3")
        #expect(store.highlightDetail(id: "hl_3")?.text == "문장 3")
    }

    // MARK: - 로그아웃 전에 시작한 요청 (위험: 데이터노출)

    @Test(
        "SET-04 clear() 전에 시작한 GET /highlights/{id}가 clear() 뒤에 옴 → highlight(id:)·highlightDetail(id:) nil. 대조군: clear() 뒤에 시작한 GET은 넣음",
        .timeLimit(.minutes(1))
    )
    func detailStartedBeforeClearIsDropped() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        server.hold(.detail, call: 1)

        let late = Task { try? await store.loadHighlight(id: "hl_2") }
        await server.arrival(.detail, calls: 1)
        store.clear()
        server.release(.detail, call: 1)
        _ = await late.value

        #expect(server.callCount(.detail) == 1)
        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)

        // 대조군: clear() 뒤에 시작한 요청은 넣는다.
        _ = try await store.loadHighlight(id: "hl_2")
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")
        #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2")
    }

    @Test(
        "SET-04 clear() 전에 시작한 GET /highlights가 clear() 뒤에 옴 → hl_1~hl_4 highlight(id:) nil. 대조군: clear() 뒤에 시작한 GET은 넣음",
        .timeLimit(.minutes(1))
    )
    func listStartedBeforeClearIsDropped() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        server.hold(.list, call: 1)

        let late = Task { try? await store.loadHighlights(bookId: nil, query: nil, cursor: nil) }
        await server.arrival(.list, calls: 1)
        store.clear()
        server.release(.list, call: 1)
        _ = await late.value

        #expect(server.callCount(.list) == 1)
        for id in ["hl_1", "hl_2", "hl_3", "hl_4"] {
            #expect(store.highlight(id: id) == nil, "\(id)")
            #expect(store.highlightDetail(id: id) == nil, "\(id)")
        }

        // 대조군: clear() 뒤에 시작한 요청은 넣는다.
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        #expect(store.highlight(id: "hl_1")?.text == "문장 1")
        #expect(store.highlight(id: "hl_4")?.text == "문장 4")
    }

    @Test(
        "SET-04 clear() 전에 보낸 PATCH의 응답이 clear() 뒤에 옴 → highlight(id:)·highlightDetail(id:) nil. 대조군: clear() 뒤에 보낸 PATCH는 넣음",
        .timeLimit(.minutes(1))
    )
    func editStartedBeforeClearIsDropped() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_2")
        server.hold(.edit, call: 1)

        let late = Task { try? await store.editHighlight(id: "hl_2", text: "고친 글", method: .manual) }
        await server.arrival(.edit, calls: 1)
        store.clear()
        server.release(.edit, call: 1)
        _ = await late.value

        #expect(server.editCalls == [.init(id: "hl_2", text: "고친 글", method: .manual)])
        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)

        // 대조군: clear() 뒤에 보낸 고치기는 넣는다.
        _ = try await store.editHighlight(id: "hl_3", text: "새로 고친 글", method: .manual)
        #expect(store.highlight(id: "hl_3")?.text == "새로 고친 글")
        #expect(store.highlightDetail(id: "hl_3")?.text == "새로 고친 글")
    }
}
