import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// 책 추가의 책 검색: 제목으로 찾고, 고르면 제목·저자를 채우고 표지 주소와 ISBN을 함께 넣는다.
@Suite
@MainActor
struct BookSearchAddTests {
    private static let found = FoundBook(
        title: "데미안", authors: ["헤르만 헤세"], publisher: "민음사", isbn: "9788937460449",
        coverUrl: URL(string: "https://search1.kakaocdn.net/thumb/demian.jpg"))

    @Test(
        "제목 \"데미안\" 검색 누름 → 검색 1번, 결과 고름 → 제목·저자 채움, 추가 본문에 ISBN·표지. 대조군: 누르기 전 0번, 같은 말 다시 눌러도 1번"
    )
    func pickFillsAndSendsCover() async throws {
        let search = FakeBookSearchAPI(.success([Self.found]))
        let add = RecordingBookAddAPI()
        let model = BookAddModel(
            bookAddAPI: add, titleMaxLength: 100, authorMaxLength: 100, bookSearchAPI: search)

        // 대조군: 글자를 쳐도 누르기 전에는 부르지 않는다.
        model.title = "데미안"
        #expect(search.queries == [])

        await model.search()
        #expect(search.queries == ["데미안"])
        #expect(model.searchResults.map(\.title) == ["데미안"])

        // 대조군: 같은 말을 다시 눌러도 부르지 않는다.
        await model.search()
        #expect(search.queries == ["데미안"])

        model.pick(Self.found)
        #expect(model.title == "데미안")
        #expect(model.author == "헤르만 헤세")
        #expect(model.searchResults == [])

        await model.add()
        #expect(add.founds.map { $0?.isbn } == ["9788937460449"])
        #expect(add.founds.map { $0?.coverUrl?.absoluteString } == ["https://search1.kakaocdn.net/thumb/demian.jpg"])
    }

    @Test("고른 뒤 제목을 고침 → 고른 책 버림, 추가 본문에 표지 없음. 대조군: 고치지 않으면 표지 있음")
    func editingTitleDropsPick() async throws {
        let add = RecordingBookAddAPI()
        let model = BookAddModel(
            bookAddAPI: add, titleMaxLength: 100, authorMaxLength: 100,
            bookSearchAPI: FakeBookSearchAPI(.success([Self.found])))
        model.pick(Self.found)
        // 대조군
        #expect(model.picked?.isbn == "9788937460449")

        model.title = "데미안 2"
        #expect(model.picked == nil)

        await model.add()
        #expect(add.founds.count == 1)
        #expect(add.founds.first == .some(nil))
    }

    @Test("검색 503 → 결과 없음, 직접 입력으로 추가 가능. 대조군: 검색 없는 시트는 검색을 부르지 않음")
    func searchFailureFallsBackToManual() async throws {
        let search = FakeBookSearchAPI(
            .failure(.server(status: 503, code: "BOOK_SEARCH_UNAVAILABLE", message: "검색 불가")))
        let model = BookAddModel(
            bookAddAPI: RecordingBookAddAPI(), titleMaxLength: 100, authorMaxLength: 100, bookSearchAPI: search)
        model.title = "데미안"
        await model.search()
        #expect(search.queries == ["데미안"])
        #expect(model.searchResults == [])
        #expect(model.canAdd)

        // 대조군
        let plain = BookAddModel(bookAddAPI: RecordingBookAddAPI(), titleMaxLength: 100, authorMaxLength: 100)
        plain.title = "데미안"
        await plain.search()
        #expect(plain.isSearchEnabled == false)
        #expect(plain.searchResults == [])
    }
}

/// 책 검색 가짜. 받은 검색어를 남기고 정한 결과를 돌려준다.
final class FakeBookSearchAPI: BookSearchAPI, Sendable {
    private let result: Result<[FoundBook], APIError>
    private let received = Mutex<[String]>([])

    init(_ result: Result<[FoundBook], APIError>) {
        self.result = result
    }

    var queries: [String] { received.withLock { $0 } }

    func searchBooks(query: String) async throws -> [FoundBook] {
        received.withLock { $0.append(query) }
        return try result.get()
    }
}

/// 고른 책까지 받는 책 추가 가짜.
final class RecordingBookAddAPI: BookAddAPI, Sendable {
    private let received = Mutex<[FoundBook?]>([])

    var founds: [FoundBook?] { received.withLock { $0 } }

    func addBook(title: String, author: String?) async throws -> Book {
        try await addBook(title: title, author: author, found: nil)
    }

    func addBook(title: String, author: String?, found: FoundBook?) async throws -> Book {
        received.withLock { $0.append(found) }
        return Book(id: "bk_new", title: title, author: author, highlightCount: 0)
    }
}
