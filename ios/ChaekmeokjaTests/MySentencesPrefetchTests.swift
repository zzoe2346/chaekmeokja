import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 탭(쇼츠)을 처음 열 때 번쩍이지 않는지.
/// 앱이 켜진 뒤 `DataStore`가 첫 쪽을 미리 받아 두면 모델이 처음부터 loaded이고,
/// 다시 받는 동안 단계와 보던 장이 그대로다.
@Suite
@MainActor
struct MySentencesPrefetchTests {
    @Test("첫 쪽을 미리 받아 둔 뒤 문장 탭 모델을 만들면 onAppear 전에도 loaded, 줄 4개. 대조군: 미리 받지 않으면 loading")
    func prefetchedFirstPageIsLoaded() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.store(server)
        await store.prefetchHighlights()

        let model = Self.model(store)

        #expect(model.phase == .loaded)
        #expect(model.rows.count == 4)
        #expect(model.showsShorts)

        let cold = Self.model(Self.store(StoreFakeHighlightServer(StoreFixtures.highlights)))
        #expect(cold.phase == .loading)
    }

    @Test("미리 받은 목록으로 연 뒤 처음 보일 때 다시 받음 → 응답 전에도 loaded, 받은 뒤에도 loaded", .timeLimit(.minutes(1)))
    func firstAppearAfterPrefetchKeepsLoaded() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = Self.store(server)
        await store.prefetchHighlights()
        let model = Self.model(store)

        server.hold(.list, call: 2)
        let appear = Task { await model.onAppear() }
        await server.arrival(.list, calls: 2)

        #expect(model.phase == .loaded)
        #expect(model.rows.count == 4)

        server.release(.list, call: 2)
        await appear.value

        #expect(model.phase == .loaded)
        #expect(model.rows.count == 4)
    }

    @Test("로그아웃(clear) 뒤에는 미리 받은 목록을 쓰지 않는다 → 새 모델은 loading")
    func clearDropsPrefetchedPage() async throws {
        let store = Self.store(StoreFakeHighlightServer(StoreFixtures.highlights))
        await store.prefetchHighlights()
        store.clear()

        #expect(Self.model(store).phase == .loading)
    }

    @Test("한 책으로 연 목록은 미리 받은 모든 책 목록을 쓰지 않는다 → loading")
    func bookListIgnoresPrefetch() async throws {
        let store = Self.store(StoreFakeHighlightServer(StoreFixtures.highlights))
        await store.prefetchHighlights()

        let model = MySentencesModel(store: store, bookId: "book-x", now: { StoreFixtures.now })

        #expect(model.phase == .loading)
    }

    @Test("새로 고침은 장을 처음으로 돌리지 않음(listResetNumber 그대로). 책 고르기·섞기는 처음으로(번호가 오름)")
    func onlyUserChangesResetPage() async throws {
        let store = Self.store(StoreFakeHighlightServer(StoreFixtures.highlights))
        let model = Self.model(store)
        await model.onAppear()
        let start = model.listResetNumber

        await model.refresh()
        #expect(model.listResetNumber == start)

        model.setShuffled(!model.isShuffled)
        #expect(model.listResetNumber == start + 1)

        await model.selectBook(nil)
        #expect(model.listResetNumber == start + 2)
    }

    @Test("마지막으로 본 장의 책 색을 남김 → 새 모델의 불러오는 중 바탕 색. 남긴 것이 없으면 0")
    func remembersLastPagePalette() throws {
        let suiteName = "MySentencesPrefetchTests.\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = Self.store(StoreFakeHighlightServer(StoreFixtures.highlights))

        let first = MySentencesModel(store: store, preferences: defaults)
        #expect(first.loadingPaletteIndex == 0)

        first.rememberPage(paletteIndex: 3)

        let second = MySentencesModel(store: store, preferences: defaults)
        #expect(second.loadingPaletteIndex == 3)
    }

    private static func store(_ server: StoreFakeHighlightServer) -> DataStore {
        DataStore(highlightsAPI: server, allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books)))
    }

    private static func model(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(store: store, now: { now }, timeZone: StoreFixtures.seoul)
    }
}
