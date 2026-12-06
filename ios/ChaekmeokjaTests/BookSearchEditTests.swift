import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// 책 고치기의 책 찾기: 찾아서 고르면 제목·저자를 채우고, 저장하면 표지 주소·ISBN·출판사도 바꾼다.
@Suite
@MainActor
struct BookSearchEditTests {
    private static let found = FoundBook(
        title: "데미안", authors: ["헤르만 헤세"], publisher: "민음사", isbn: "9788937460449",
        coverUrl: URL(string: "https://search1.kakaocdn.net/thumb/demian.jpg"))

    private static func model(edit: FoundRecordingEditAPI, search: FakeBookSearchAPI) -> BookDetailModel {
        BookDetailModel(
            id: "bk_1",
            store: DataStore(
                highlightsAPI: FakeBookHighlightsAPI(.success(BookDetailFixtures.highlightPage([]))),
                bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book())),
                bookEditAPI: edit,
                actionsAPI: FakeActionsAPI(
                    todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)]
                )
            ),
            openRoute: { _ in },
            bookSearchAPI: search
        )
    }

    @Test("고치기에서 검색 누름 → 고름 → 저장 → PATCH에 표지·ISBN. 대조군: 고르지 않고 제목만 고치면 표지 칸 없음")
    func pickChangesCover() async throws {
        let edit = FoundRecordingEditAPI()
        let search = FakeBookSearchAPI(.success([Self.found]))
        let model = Self.model(edit: edit, search: search)
        await model.onAppear()

        // 대조군
        model.startEditing()
        model.editTitle = "다른 제목"
        await model.saveEdit()
        #expect(edit.founds.count == 1)
        #expect(edit.founds.first == .some(nil))

        model.startEditing()
        #expect(model.canSaveEdit == false)
        model.editTitle = "데미안"
        await model.searchForEdit()
        #expect(search.queries == ["데미안"])
        model.pickForEdit(Self.found)
        #expect(model.editAuthor == "헤르만 헤세")
        #expect(model.editCoverURL?.absoluteString == "https://search1.kakaocdn.net/thumb/demian.jpg")
        await model.saveEdit()

        #expect(edit.founds.count == 2)
        #expect(edit.founds.last??.isbn == "9788937460449")
        #expect(edit.founds.last??.coverUrl?.absoluteString == "https://search1.kakaocdn.net/thumb/demian.jpg")
    }
}

/// 고른 책까지 받는 책 고치기 가짜. 받은 제목으로 책을 돌려준다.
final class FoundRecordingEditAPI: BookEditAPI, Sendable {
    private let received = Mutex<[FoundBook?]>([])

    var founds: [FoundBook?] { received.withLock { $0 } }

    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        try await updateBook(id: id, title: title, author: author, status: status, found: nil)
    }

    func updateBook(
        id: String, title: String?, author: BookAuthorChange, status: BookStatus?, found: FoundBook?
    ) async throws -> BookDetail {
        received.withLock { $0.append(found) }
        var book = BookDetailFixtures.book()
        if let title { book.title = title }
        book.coverUrl = found?.coverUrl
        return book
    }

    func deleteBook(id: String) async throws {}
}
