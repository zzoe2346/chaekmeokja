import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 홈 오늘의 문장 카드가 쇼츠 장과 같은 책 색·울림·한 줄 감상을 받는지. 값은 문장 상세에서 읽는다.
@Suite
@MainActor
struct LibraryTodayBookCardTests {
    private static func model(detail: HighlightDetail, store: DataStore? = nil) -> (LibraryModel, DataStore) {
        let store =
            store
            ?? DataStore(highlightDetailAPI: ReviewCardDetailAPI(detail: [.success(detail)]))
        let model = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full(todayReview: LibraryFixtures.todayReview()))),
            cache: LibraryCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)),
            userID: LibraryFixtures.userA,
            store: store
        )
        return (model, store)
    }

    @Test(
        "HOME-TODAY V1 오늘의 문장 상세(책 bk_a, 울림 4, 감상 \"다시 읽기\")를 받은 뒤 → todayCard.book 책 색 index(for: 책 id), feeling 별 4 \"새겨짐\", note \"다시 읽기\", 날짜 줄 있음. 대조군: 상세를 받기 전에는 울림·감상 nil"
    )
    func cardReadsDetail() async throws {
        let book = HighlightBookLabel(id: "bk_a", title: "[책 제목]")
        var detail = HighlightDetailFixtures.detail(id: "hl_9", book: book)
        detail.feeling = HighlightFeeling(rating: 4, emotions: [], memo: " 다시 읽기 ", updatedAt: .now)
        let (model, _) = Self.model(detail: detail)
        await model.onAppear()

        // 대조군: 상세를 받기 전.
        let before = try #require(model.todayCard)
        #expect(before.feeling == nil)
        #expect(before.note == nil)

        await model.loadTodayDetail()

        let card = try #require(model.todayCard)
        #expect(card.book?.paletteIndex == BookCoverPalette.index(for: "bk_a"))
        #expect(card.book?.title == "[책 제목]")
        #expect(card.feeling == FeelingLine.Content(rating: 4, levelName: "새겨짐"))
        #expect(card.note == "다시 읽기")
        #expect(card.dateText?.isEmpty == false)
        #expect(card.text == "작은 습관이 큰 차이를 만든다")
    }

    @Test(
        "HOME-TODAY V2 상세에 울림·감상이 없고 책도 모르면 → feeling nil, note nil, book nil(기본 면). 대조군: 같은 서재에 같은 제목의 읽는 책이 있으면 그 책 색"
    )
    func cardWithoutFeelingOrBook() async throws {
        let detail = HighlightDetailFixtures.detail(id: "hl_9", book: nil)
        let (model, _) = Self.model(detail: detail)
        await model.onAppear()
        await model.loadTodayDetail()

        let card = try #require(model.todayCard)
        #expect(card.feeling == nil)
        #expect(card.note == nil)
        // 가짜 서재의 읽는 책 제목은 "[책 제목]"이 아니다.
        #expect(card.book == nil)

        // 대조군: 읽는 책 중 같은 제목이 있으면 그 책 색.
        let library = Library(
            pending: [], pendingTotal: 0,
            readingBooks: [Library.ReadingBook(id: "bk_t", title: "[책 제목]", highlightCount: 1)],
            readingBookTotal: 1, todayReview: LibraryFixtures.todayReview(), recentHighlights: [],
            finishedBookCount: 0)
        let titled = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(library)),
            cache: LibraryCache(directory: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)),
            userID: LibraryFixtures.userA,
            store: DataStore()
        )
        await titled.onAppear()
        let titledCard = try #require(titled.todayCard)
        #expect(titledCard.book?.paletteIndex == BookCoverPalette.index(for: "bk_t"))
    }
}
