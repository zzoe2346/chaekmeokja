import APIClient
import Foundation

@testable import Chaekmeokja

/// 책 고르기 시트 안에 책 추가를 쌓는 테스트(SEO-209)가 쓰는 도우미.

/// 책이 있는 서재 화면 모델과 책 목록·책 추가·세션 시작 가짜. 띄우라고 한 세션 화면은 `presented`에 남는다.
/// 캐시는 임시 폴더에 둔다.
@MainActor
struct BookPickerPushHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let booksAPI: FakeBookListAPI
    let sessionStartAPI: FakeSessionStartAPI
    let presented: SessionPresentRecorder

    init(
        bookAddAPI: any BookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook)),
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_n")),
        directory: URL
    ) {
        let presented = SessionPresentRecorder()
        let page = BookPage(
            items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: BookPickerFixtures.lastReadAt),
            nextCursor: nil
        )
        // 고르기 목록을 다시 불러도 받을 쪽을 넉넉히 둔다.
        let booksAPI = FakeBookListAPI(reading: [page, page, page])
        self.libraryAPI = FakeLibraryAPI(.success(LibraryFixtures.full()))
        self.booksAPI = booksAPI
        self.sessionStartAPI = sessionStartAPI
        self.presented = presented
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: bookAddAPI,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) },
            store: DataStore(booksAPI: booksAPI)
        )
    }

    /// 서재를 불러오고 독서 시작으로 책 고르기 시트를 연다. 고르기 목록도 불러온다.
    func openPicker() async -> BookPickerModel? {
        await model.onAppear()
        model.startReading()
        await model.bookPicker?.onAppear()
        return model.bookPicker
    }
}
