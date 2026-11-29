import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 내 문장(S12)을 한 번 받은 뒤 새로 고치면 불러오는 중이 보이지 않는지(SEO-212).
/// 서버 가짜(`StoreFakeHighlightServer`)로 `GET /highlights`를 번호마다 멈춘다.
@Suite
@MainActor
struct MySentencesRefreshTests {
    @Test(
        "문장 4개를 받은 뒤 당겨서 새로 고침 → GET 응답 전에도 단계 loaded, 줄 4개 / 문장 0개(빈 상태)를 받은 뒤 새로 고침 → 응답 전에도 loaded. 대조군: 처음 받을 때 응답 전 → loading",
        .timeLimit(.minutes(1))
    )
    func refreshKeepsLoadedPhase() async throws {
        // 문장 4개
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let model = Self.model(server)
        await model.onAppear()
        try #require(model.phase == .loaded)
        try #require(model.rows.count == 4)

        server.hold(.list, call: 2)
        let refresh = Task { await model.refresh() }
        await server.arrival(.list, calls: 2)

        #expect(model.phase == .loaded)
        #expect(model.rows.count == 4)

        server.release(.list, call: 2)
        await refresh.value

        #expect(model.phase == .loaded)

        // 문장 0개
        let emptyServer = StoreFakeHighlightServer([])
        let empty = Self.model(emptyServer)
        await empty.onAppear()
        try #require(empty.phase == .loaded)
        try #require(empty.emptyState != nil)

        emptyServer.hold(.list, call: 2)
        let emptyRefresh = Task { await empty.refresh() }
        await emptyServer.arrival(.list, calls: 2)

        #expect(empty.phase == .loaded)

        emptyServer.release(.list, call: 2)
        await emptyRefresh.value

        #expect(empty.phase == .loaded)
        #expect(empty.emptyState != nil)

        // 대조군: 처음 받을 때
        let firstServer = StoreFakeHighlightServer(StoreFixtures.highlights)
        firstServer.hold(.list, call: 1)
        let first = Self.model(firstServer)
        let appear = Task { await first.onAppear() }
        await firstServer.arrival(.list, calls: 1)

        #expect(first.phase == .loading)

        firstServer.release(.list, call: 1)
        await appear.value

        #expect(first.phase == .loaded)
    }

    private static func model(_ server: StoreFakeHighlightServer) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: DataStore(
                highlightsAPI: server, allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books))),
            now: { now },
            timeZone: StoreFixtures.seoul
        )
    }
}
