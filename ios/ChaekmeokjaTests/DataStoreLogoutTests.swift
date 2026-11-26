import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 로그아웃하면 `DataStore`의 문장 본문을 비우는지(SEO-157). (위험: 데이터노출)
@Suite
@MainActor
struct DataStoreLogoutTests {
    @Test(
        "SET-04 로그인 뒤 AppModel.dataStore로 문장을 받음 → 로그아웃(logout()) → highlight(id:)·highlightDetail(id:) nil. 대조군: 로그아웃 전에는 남음"
    )
    func logoutClearsHighlights() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let store = harness.model.dataStore
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.loadHighlight(id: "hl_2")

        // 대조군: 로그인 상태에서는 남는다. AppModel의 문장 API로 받았다.
        #expect(harness.server.callCount(.list) == 1)
        #expect(store.highlight(id: "hl_1")?.text == "문장 1")
        #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2")

        let result = await harness.model.logout()

        #expect(result == .done)
        #expect(harness.model.state == .signIn)
        for id in ["hl_1", "hl_2", "hl_3", "hl_4"] {
            #expect(harness.model.dataStore.highlight(id: id) == nil, "\(id)")
            #expect(harness.model.dataStore.highlightDetail(id: id) == nil, "\(id)")
        }
    }

    @Test(
        "SET-04 로그인 뒤 문장을 받음 → AuthEvent.loggedOut → highlight(id:)·highlightDetail(id:) nil. 대조군: loggedOut 전에는 남음"
    )
    func loggedOutEventClearsHighlights() async throws {
        let harness = DataStoreAppHarness()
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let store = harness.model.dataStore
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        _ = try await store.loadHighlight(id: "hl_2")

        // 대조군: 로그인 상태에서는 남는다.
        #expect(store.highlight(id: "hl_1")?.text == "문장 1")
        #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2")

        harness.tokenStore.clear()
        harness.model.handle(.loggedOut)

        #expect(harness.model.state == .signIn)
        for id in ["hl_1", "hl_2", "hl_3", "hl_4"] {
            #expect(harness.model.dataStore.highlight(id: id) == nil, "\(id)")
            #expect(harness.model.dataStore.highlightDetail(id: id) == nil, "\(id)")
        }
    }

    @Test("SET-04 store.clear() → 받은 문장·상세 nil. 대조군: clear를 부르지 않은 다른 store는 그대로")
    func clearEmptiesStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreFixtures.store(server)
        let other = StoreFixtures.store(StoreFakeHighlightServer(StoreFixtures.highlights))
        for target in [store, other] {
            _ = try await target.loadHighlights(bookId: nil, query: nil, cursor: nil)
            _ = try await target.loadHighlight(id: "hl_2")
        }

        store.clear()

        #expect(store.highlight(id: "hl_1") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)

        // 대조군
        #expect(other.highlight(id: "hl_1")?.text == "문장 1")
        #expect(other.highlightDetail(id: "hl_2")?.text == "문장 2")
    }
}
