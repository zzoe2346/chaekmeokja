import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세(S13)의 지우기가 누른 순간 화면에서 빠지고, 이미 받은 문장을 다시 열면 불러오는 중이 보이지 않는지(SEO-212).
/// 서버 가짜(`StoreFakeHighlightServer`)는 문장 넷(`StoreFixtures.highlights`), 연 문장은 hl_2("문장 2").
@Suite
@MainActor
struct HighlightDetailInstantTests {
    // MARK: 지우기

    @Test(
        "확인 \"지우기\" → DELETE 응답 전에 본문 빠짐(detail nil), 단계 loaded(지운 문장 화면 아님), 메뉴 꺼짐. 500 → 본문 \"문장 2\" 돌아옴, 실패 알림, 닫힘 0번",
        .timeLimit(.minutes(1))
    )
    func deleteHidesBeforeReplyAndRestoresOnFailure() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        server.scriptDelete(.failure(StoreFixtures.serverError))
        let store = try await Self.loadedStore(server)
        let dismiss = InstantDismissCounter()
        let model = Self.model(store, onDismiss: { dismiss.count += 1 })
        await model.onAppear()
        try #require(model.detail?.text == "문장 2")
        model.startDelete()
        server.hold(.delete, call: 1)

        let delete = Task { await model.confirmDelete() }
        await server.arrival(.delete, calls: 1)

        // 응답 전
        #expect(model.detail == nil)
        #expect(model.phase == .loaded)
        #expect(model.isMenuEnabled == false)

        server.release(.delete, call: 1)
        await delete.value

        #expect(server.deleteIDs == ["hl_2"])
        #expect(model.detail?.text == "문장 2")
        #expect(model.phase == .loaded)
        #expect(model.isDeleteErrorPresented == true)
        #expect(model.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(dismiss.count == 0)
    }

    @Test(
        "확인 \"지우기\" 204 → 응답 전에 본문 빠짐, 단계 loaded / 응답 뒤 닫힘 1번, 닫히는 동안 단계 loaded(지운 문장 화면으로 바뀌지 않음), 실패 알림 없음",
        .timeLimit(.minutes(1))
    )
    func deleteSuccessClosesWithoutDeletedScreen() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let dismiss = InstantDismissCounter()
        let model = Self.model(store, onDismiss: { dismiss.count += 1 })
        await model.onAppear()
        model.startDelete()
        server.hold(.delete, call: 1)

        let delete = Task { await model.confirmDelete() }
        await server.arrival(.delete, calls: 1)

        // 응답 전
        #expect(model.detail == nil)
        #expect(model.phase == .loaded)
        #expect(dismiss.count == 0)

        server.release(.delete, call: 1)
        await delete.value

        #expect(server.deleteIDs == ["hl_2"])
        #expect(dismiss.count == 1)
        #expect(model.phase == .loaded)
        #expect(model.isDeleteErrorPresented == false)
        #expect(store.isHighlightDeleted(id: "hl_2"))
    }

    // MARK: 다시 열기

    @Test(
        "앞서 연 hl_2를 다시 열기 → onAppear 전부터 단계 loaded, 본문 \"문장 2\". 다시 받는 GET 응답 전에도 loaded. 대조군: 상세를 받은 적 없는 hl_3 → loading",
        .timeLimit(.minutes(1))
    )
    func reopenSkipsLoading() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let first = Self.model(store)
        await first.onAppear()
        try #require(server.callCount(.detail) == 1)
        try #require(first.phase == .loaded)

        // 다시 열기
        let again = Self.model(store)

        #expect(again.phase == .loaded)
        #expect(again.detail?.text == "문장 2")

        server.hold(.detail, call: 2)
        let appear = Task { await again.onAppear() }
        await server.arrival(.detail, calls: 2)

        // 다시 받는 응답 전
        #expect(again.phase == .loaded)
        #expect(again.detail?.text == "문장 2")

        server.release(.detail, call: 2)
        await appear.value

        #expect(again.phase == .loaded)
        #expect(again.detail?.text == "문장 2")

        // 대조군: 목록에만 있고 상세는 받은 적 없는 문장
        let fresh = Self.model(store, id: "hl_3")

        #expect(fresh.phase == .loading)
    }

    // MARK: - 도우미

    /// 문장 넷을 목록으로 받아 둔 store. 상세는 받지 않았다.
    private static func loadedStore(_ server: StoreFakeHighlightServer) async throws -> DataStore {
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        return store
    }

    private static func model(
        _ store: DataStore,
        id: String = "hl_2",
        onDismiss: @escaping @MainActor () -> Void = {}
    ) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(
            id: id,
            store: store,
            now: { now },
            timeZone: StoreFixtures.seoul,
            editMaxLength: 2000,
            onDismiss: onDismiss
        )
    }
}

/// 닫힘 횟수.
@MainActor
private final class InstantDismissCounter {
    var count = 0
}
