import APIClient
import Foundation

@testable import Chaekmeokja

/// 첫 책 카드(LIB-08) 테스트가 쓰는 서재와 도우미.

enum FirstBookFixtures {
    /// 읽는 책 0권, 다 읽은 책 0권.
    static let noBooks = LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 0)
    /// 읽는 책 0권, 다 읽은 책 2권.
    static let onlyFinished = LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 2)

    /// 책을 넣은 뒤 다시 받은 서재(읽는 책 1권).
    static func afterAdd(finishedBookCount: Int = 0) -> Library {
        LibraryFixtures.empty(readingBookTotal: 1, finishedBookCount: finishedBookCount)
    }

    /// 읽는 책 0권, 다 읽은 책 2권, 오늘의 문장 있음.
    static let finishedWithTodayReview = Library(
        pending: [],
        pendingTotal: 0,
        readingBooks: [],
        readingBookTotal: 0,
        todayReview: LibraryFixtures.todayReview(),
        recentHighlights: [],
        finishedBookCount: 2
    )

    static let sessionOffline = APIError.network(.notConnectedToInternet)
    static let titleTooLong = APIError.server(status: 422, code: "VALIDATION_FAILED", message: "제목이 너무 길어요")
    static let duplicateBk9 = BookAddError.duplicate(existingBookId: "bk_9")
}

/// 서재 화면 모델과 책 추가·세션 시작 가짜. 띄우라고 한 세션 화면은 `presented`에 남는다. 캐시는 임시 폴더에 둔다.
@MainActor
struct FirstBookHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let sessionStartAPI: FakeSessionStartAPI
    let presented: SessionPresentRecorder

    init(
        libraryAPI: FakeLibraryAPI,
        bookAddAPI: any BookAddAPI,
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_n")),
        bookTitleMaxLength: Int? = 100,
        directory: URL
    ) {
        let presented = SessionPresentRecorder()
        self.libraryAPI = libraryAPI
        self.sessionStartAPI = sessionStartAPI
        self.presented = presented
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: bookAddAPI,
            bookTitleMaxLength: bookTitleMaxLength,
            bookAuthorMaxLength: 100,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) },
            store: DataStore()
        )
    }
}
