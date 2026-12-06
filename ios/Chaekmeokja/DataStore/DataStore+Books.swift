import APIClient
import Foundation

/// 책. 목록(`GET /books`)과 상세(`GET /books/{id}`)가 같은 책을 한 곳에 넣는다.
///
/// 책을 고치면 그 책 문장의 책 제목도, 책을 지우면 그 책의 문장과 해보기도 여기서 함께 고친다(ADR 0038).
extension DataStore {
    // MARK: 읽기

    /// 책 하나(목록 모양). 상세만 받았으면 상세 값으로 채운다. 받은 적 없거나 지웠으면 nil.
    func book(id: String) -> Book? {
        books[id]
    }

    /// 책 상세. 상세를 받은 적 없거나 지웠으면 nil.
    func bookDetail(id: String) -> BookDetail? {
        bookDetails[id]
    }

    /// 지운 책인지. 따로 받은 목록(서재의 `GET /library`)이 거른다.
    func isBookDeleted(id: String) -> Bool {
        deletedBookIds.contains(id)
    }

    // MARK: 받기

    /// `GET /books?status=`. 받은 책을 넣고 그 쪽을 돌려준다. 화면은 순서(ID)만 갖고 값은 여기서 읽는다.
    /// - Throws: `APIError`
    func loadBooks(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        let number = nextRequestNumber()
        let api = booksAPI
        let page = try await Task { try await api.books(status: status, cursor: cursor, limit: limit) }.value
        put(page.items, number: number)
        return page
    }

    /// `GET /books`, 상태 없이(내 문장의 책 고르기).
    /// - Throws: `APIError`
    func loadAllBooks(cursor: String?) async throws -> BookPage {
        let number = nextRequestNumber()
        let api = allBooksAPI
        let page = try await Task { try await api.allBooks(cursor: cursor) }.value
        put(page.items, number: number)
        return page
    }

    /// `GET /books/{id}`. 404면 책과 그 책의 문장을 빼고 다시 던진다.
    /// - Throws: `APIError`
    func loadBook(id: String) async throws -> BookDetail {
        let number = nextRequestNumber()
        let api = bookDetailAPI
        let result = await Task { try await api.bookDetail(id: id) }.result
        switch result {
        case .success(let detail):
            if claim(Self.bookKey(id), number: number) { put(detail) }
            return bookDetails[id] ?? detail
        case .failure(let error):
            if case APIError.server(status: 404, _, _) = error, claim(Self.bookKey(id), number: number) {
                removeBook(id: id)
            }
            throw error
        }
    }

    // MARK: 고치기

    /// `PATCH /books/{id}`. 응답으로 책과 그 책 문장의 책 제목을 바로 고친다.
    /// 번호는 응답이 온 뒤에 받는다(`editHighlight`와 같은 까닭). 응답 전에 시작한 받기가 늦게 와도 덮지 않는다.
    /// - Throws: `APIError`. 409 `BOOK_DUPLICATE`, 422, 404
    func updateBook(
        id: String, title: String?, author: BookAuthorChange, status: BookStatus?, found: FoundBook? = nil,
        publisher: BookTextChange = .keep
    ) async throws -> BookDetail {
        let startNumber = nextRequestNumber()
        let api = bookEditAPI
        let updated = try await Task {
            try await api.updateBook(
                id: id, title: title, author: author, status: status, found: found, publisher: publisher)
        }.value
        // 고치기를 보낸 뒤 로그아웃했으면 쓰지 않는다.
        guard startNumber > clearedNumber else { return updated }
        let number = nextRequestNumber()
        guard claim(Self.bookKey(id), number: number) else { return updated }
        put(updated)
        renameHighlights(bookId: id, title: updated.title, number: number)
        return updated
    }

    /// `DELETE /books/{id}`. 204·404면 책과 그 책의 문장, 해보기를 한 번에 뺀다(위험: 부분실패).
    /// 번호는 응답이 온 뒤에 받는다.
    /// - Throws: 204·404가 아니면 `APIError`(404는 이미 없는 책이라 지운 것으로 본다). 409 `BOOK_HAS_OPEN_SESSION`이면 아무것도 빼지 않는다
    func deleteBook(id: String) async throws {
        let startNumber = nextRequestNumber()
        let api = bookEditAPI
        let result = await Task { try await api.deleteBook(id: id) }.result
        switch result {
        case .success, .failure(APIError.server(status: 404, _, _)):
            guard startNumber > clearedNumber else { return }
            if claim(Self.bookKey(id), number: nextRequestNumber()) { removeBook(id: id) }
        case .failure(let error):
            throw error
        }
    }

    // MARK: 내부

    /// 늦은 응답 번호의 열쇠. 문장 ID와 겹치지 않게 앞에 붙인다.
    private static func bookKey(_ id: String) -> String { "book:\(id)" }

    private func put(_ items: [Book], number: Int) {
        for item in items where claim(Self.bookKey(item.id), number: number) {
            guard !deletedBookIds.contains(item.id) else { continue }
            books[item.id] = item
        }
    }

    private func put(_ detail: BookDetail) {
        deletedBookIds.remove(detail.id)
        bookDetails[detail.id] = detail
        let lastReadAt = books[detail.id]?.lastReadAt
        books[detail.id] = Book(
            id: detail.id, title: detail.title, author: detail.author, highlightCount: detail.highlightCount,
            lastReadAt: lastReadAt, coverUrl: detail.coverUrl)
    }

    /// 그 책 문장의 책 제목을 고친다. 고치기 전에 시작한 문장 받기가 옛 제목으로 덮지 않게 번호를 적는다.
    private func renameHighlights(bookId: String, title: String, number: Int) {
        for (highlightId, highlight) in highlights where highlight.book?.id == bookId {
            guard claim(highlightId, number: number) else { continue }
            var renamed = highlight
            renamed.book?.title = title
            highlights[highlightId] = renamed
        }
    }

    /// 책과 그 책의 문장, 해보기를 뺀다. 한 메서드 안에서 함께 지워 책만 빠지고 문장이 남는 일이 없게 한다.
    private func removeBook(id: String) {
        // 문장을 빼기 전에 해보기부터 뺀다(출처 문장으로 그 책의 해보기를 알아본다).
        removeActions(bookId: id)
        books[id] = nil
        bookDetails[id] = nil
        deletedBookIds.insert(id)
        let highlightIds = highlights.values.filter { $0.book?.id == id }.map(\.id)
        for highlightId in highlightIds {
            highlights[highlightId] = nil
            highlightExtras[highlightId] = nil
            deletedHighlightIds.insert(highlightId)
        }
    }
}
