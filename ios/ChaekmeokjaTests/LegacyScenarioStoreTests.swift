import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 지운 옛 테스트(MY-05 V37, LIB-04 V32)의 시나리오 가운데 다른 `DataStore` 테스트가 보지 않던 부분(SEO-165).
/// 옛 테스트는 화면 모델에 `apply`·`highlightDidChange`를 손으로 불렀다. 여기서는 S13이 한 store로 고치거나 지운다.
@Suite
@MainActor
struct LegacyScenarioStoreTests {
    @Test(
        "SEO-165 V15 (MY-05 V37) S12·S13이 한 store를 씀, S13에서 hl_2 쪽수를 200으로 저장 → S12 hl_2 줄 출처 \"아주 작은 습관의 힘, 200쪽\", 글·순서 그대로, GET /highlights 0번 더. 대조군: 저장 전 \", 2쪽\", hl_1 줄 \", 1쪽\" 그대로"
    )
    func pageChangeShowsOnMySentences() async throws {
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreActionFixtures.store(StoreFakeActionServer(), highlights: highlights)
        let mySentences = Self.mySentences(store)
        let photos = SinglePagePhotosAPI(page: 200)
        let detail = Self.highlightDetail(store, id: "hl_2", photosAPI: photos)
        await mySentences.onAppear()
        await detail.onAppear()
        let listsBefore = highlights.callCount(.list)

        // 대조군: 저장 전.
        try #require(mySentences.rows.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])
        #expect(mySentences.rows[1].source == "아주 작은 습관의 힘, 2쪽")

        detail.startPageEdit()
        detail.pageText = "200"
        await detail.savePage()

        let rows = mySentences.rows
        #expect(rows.map(\.id) == ["hl_1", "hl_2", "hl_3", "hl_4"])
        #expect(rows.map(\.text) == ["문장 1", "문장 2", "문장 3", "문장 4"])
        #expect(rows[1].source == "아주 작은 습관의 힘, 200쪽")
        #expect(rows[0].source == "아주 작은 습관의 힘, 1쪽")
        #expect(highlights.callCount(.list) == listsBefore)
    }

    @Test(
        "SEO-165 V16 (LIB-04 V32) 문장 5개 책, S15 미리 보기 3줄 \"문장 5개 모두 보기\" → S13이 한 store로 hl_2를 지움 → S15 다시 보임 → GET /books/{id} 1번 더, 줄 [hl_1, hl_3, hl_4], \"문장 4개 모두 보기\". 대조군: 지우기 전 줄 [hl_1, hl_2, hl_3]"
    )
    func bookDetailCountAfterDelete() async throws {
        let highlights = StoreFakeHighlightServer(Self.fiveHighlights)
        let books = StoreFakeBookServer([Self.book(highlightCount: 5)], lastReadAt: [:])
        let store = StoreActionFixtures.store(StoreFakeActionServer(), books: books, highlights: highlights)
        let book = Self.bookDetail(store)
        let detail = Self.highlightDetail(store, id: "hl_2")
        await book.onAppear()
        await detail.onAppear()

        // 대조군: 지우기 전.
        #expect(books.detailIDs == ["bk_1"])
        #expect(book.highlightRows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(book.allHighlightsText == "문장 5개 모두 보기")

        // 서버는 지운 뒤 문장 수 4를 돌려준다.
        books.scriptDetail(.success(Self.book(highlightCount: 4)))
        detail.startDelete()
        await detail.confirmDelete()
        try #require(highlights.deleteIDs == ["hl_2"])

        await book.didBecomeVisible()

        #expect(books.detailIDs == ["bk_1", "bk_1"])
        #expect(book.highlightRows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
        #expect(book.allHighlightsText == "문장 4개 모두 보기")
    }

    // MARK: - 도우미

    /// `bk_1`의 문장 다섯. 글은 "문장 N", 쪽은 N. 앞의 것이 더 최근.
    private static let fiveHighlights: [Highlight] = (1...5).map { number in
        Highlight(
            id: "hl_\(number)", text: "문장 \(number)", page: number,
            savedAt: StoreFixtures.now.addingTimeInterval(-Double(number) * 60), book: StoreFixtures.bookOne)
    }

    private static func book(highlightCount: Int) -> BookDetail {
        BookDetail(
            id: "bk_1", title: "아주 작은 습관의 힘", author: "제임스 클리어", status: .reading,
            highlightCount: highlightCount, actionCount: 0, sessionTotal: 0, sessions: [])
    }

    private static func bookDetail(_ store: DataStore) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            titleMaxLength: nil,
            authorMaxLength: nil,
            openRoute: { _ in },
            onBookChanged: {},
            onDeleted: {},
            now: { now },
            timeZone: StoreFixtures.seoul,
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in }
        )
    }

    private static func mySentences(_ store: DataStore) -> MySentencesModel {
        let now = StoreFixtures.now
        return MySentencesModel(
            store: store, bookId: nil, now: { now }, timeZone: StoreFixtures.seoul, searchDelay: .milliseconds(300))
    }

    private static func highlightDetail(
        _ store: DataStore, id: String, photosAPI: any PhotosAPI = NoPhotosAPI()
    ) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(
            id: id, store: store, now: { now }, timeZone: StoreFixtures.seoul, photosAPI: photosAPI)
    }
}

/// `PATCH /photos/{photoId}`가 늘 `page`를 돌려주는 가짜.
private struct SinglePagePhotosAPI: PhotosAPI {
    let page: Int?

    func imageURL(photoId: String) async throws -> PhotoImageURL {
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        self.page
    }
}
