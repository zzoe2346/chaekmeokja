import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 추가 테스트가 쓰는 가짜와 도우미.

/// `addBook`에 넘어온 값 하나.
struct BookAddCall: Sendable, Equatable {
    let title: String
    let author: String?
}

/// `POST /books` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 값을 남긴다.
///
/// `holdFirst`면 첫 호출은 `release()`를 부를 때까지 끝나지 않는다.
final class FakeBookAddAPI: BookAddAPI, Sendable {
    private struct State {
        var results: [Result<Book, APIError>]
        var calls: [BookAddCall] = []
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let holdFirst: Bool

    init(holdFirst: Bool = false, _ results: Result<Book, APIError>...) {
        self.holdFirst = holdFirst
        self.state = Mutex(State(results: results))
    }

    /// 받은 값, 받은 순서대로.
    var calls: [BookAddCall] {
        state.withLock { $0.calls }
    }

    var callCount: Int {
        state.withLock { $0.calls.count }
    }

    /// 멈춰 둔 첫 호출을 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func addBook(title: String, author: String?) async throws -> Book {
        let (isFirst, result) = state.withLock { state in
            state.calls.append(BookAddCall(title: title, author: author))
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (state.calls.count == 1, result)
        }
        if holdFirst, isFirst {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}

enum BookAddFixtures {
    static let duplicate = APIError.server(
        status: 409, code: "BOOK_DUPLICATE", message: "이미 서재에 있는 책이에요")
    static let validation = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "제목은 100자까지 쓸 수 있어요")
    static let offline = APIError.network(.notConnectedToInternet)

    /// 앱 설정. 길이 상한은 둘 다 5.
    static let config = AppConfig(
        minSupportedVersion: "1.0.0",
        agreements: LaunchFixtures.currentAgreements,
        bookTitleMaxLength: 5,
        bookAuthorMaxLength: 5
    )

    static let book = Book(id: "bk_7", title: "[책 제목]", author: nil, highlightCount: 0)
}

/// 서재 화면 모델과 책 추가 가짜. 캐시는 임시 폴더에 둔다.
@MainActor
struct BookAddLibraryHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let bookAddAPI: FakeBookAddAPI

    init(
        // 책이 하나도 없는 서재. 책이 있으면 "독서 시작"이 책 고르기 시트를 연다(2026-11-09-ios-reading-session SES-01).
        libraryAPI: FakeLibraryAPI = FakeLibraryAPI(.success(LibraryFixtures.empty(readingBookTotal: 0))),
        bookAddAPI: FakeBookAddAPI,
        directory: URL
    ) {
        self.libraryAPI = libraryAPI
        self.bookAddAPI = bookAddAPI
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: bookAddAPI,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            store: DataStore()
        )
    }

    /// 서재를 불러오고 독서 시작으로 책 추가 시트를 연다.
    func openSheet() async -> BookAddModel? {
        await model.onAppear()
        model.startReading()
        return model.bookAdd
    }
}

enum BookAddWaiting {
    /// `condition`이 참이 될 때까지 기다린다(넉넉히 양보한 뒤 그만둔다).
    @MainActor
    static func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}
