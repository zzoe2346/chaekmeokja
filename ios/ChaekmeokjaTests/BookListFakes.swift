import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 목록 테스트가 쓰는 가짜와 도우미.

/// `GET /books` 한 번의 입력.
struct BookListCall: Sendable, Equatable {
    let status: BookStatus
    let cursor: String?
    let limit: Int?
}

/// `GET /books` 가짜. `status`별로 넣은 쪽을 차례로 돌려주고, 받은 호출을 남긴다.
final class FakeBookListAPI: BooksAPI, Sendable {
    private struct State {
        var pages: [BookStatus: [BookPage]]
        var calls: [BookListCall] = []
    }

    private let state: Mutex<State>

    init(reading: [BookPage] = [], finished: [BookPage] = []) {
        self.state = Mutex(State(pages: [.reading: reading, .finished: finished]))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [BookListCall] {
        state.withLock { $0.calls }
    }

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        try state.withLock { state in
            state.calls.append(BookListCall(status: status, cursor: cursor, limit: limit))
            guard var pages = state.pages[status], !pages.isEmpty else {
                throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 쪽이 없어요")
            }
            let page = pages.removeFirst()
            state.pages[status] = pages
            return page
        }
    }
}

enum BookListFixtures {
    /// `bk_<시작>`부터 `count`권.
    static func books(from start: Int, count: Int) -> [Book] {
        (start..<(start + count)).map { number in
            Book(id: "bk_\(number)", title: "책 \(number)", author: nil, highlightCount: number)
        }
    }

    /// 읽는 책이 `readingBooks`만큼 오고, 모두 `readingBookTotal`권인 서재.
    static func library(readingBooks: [Book], readingBookTotal: Int, finishedBookCount: Int = 0) -> Library {
        Library(
            pending: [],
            pendingTotal: 0,
            readingBooks: readingBooks.map {
                Library.ReadingBook(id: $0.id, title: $0.title, highlightCount: $0.highlightCount)
            },
            readingBookTotal: readingBookTotal,
            todayReview: nil,
            recentHighlights: [],
            finishedBookCount: finishedBookCount
        )
    }
}

/// 책 목록 가짜를 넘긴 서재 화면 모델 하나. 캐시는 임시 폴더에 둔다.
@MainActor
struct BookListHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let booksAPI: FakeBookListAPI

    init(library: Library, booksAPI: FakeBookListAPI, directory: URL) {
        self.libraryAPI = FakeLibraryAPI(.success(library))
        self.booksAPI = booksAPI
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            store: DataStore(booksAPI: booksAPI)
        )
    }
}
