import APIClient
import Foundation
import Testing

@Suite
struct BookEditAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-bookedit-111", refreshToken: "refresh-bookedit-111")

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    /// `PATCH /books/{id}` 200 본문(`BookDetailResponse`).
    private static func bookJSON(title: String, author: String, status: String) -> String {
        """
        {
          "id": "bk_1", "title": "\(title)", "author": \(author), "status": "\(status)",
          "highlightCount": 12, "actionCount": 5, "createdAt": "2026-10-01T00:00:00Z",
          "lastReadAt": null, "sessionTotal": 0, "sessions": []
        }
        """
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test(
        "LIB-05 V26 updateBook(title:, author: .clear) → PATCH /books/{id} 본문 title, author null. 200 → BookDetail / 409 BOOK_DUPLICATE → APIError.server(409, BOOK_DUPLICATE)"
    )
    func updateClearsAuthorAndMapsDuplicate() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.bookJSON(title: "새 제목", author: "null", status: "reading")),
            .json(409, Self.errorJSON(code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")),
        ])
        let service = Self.service(fake)

        let book = try await service.updateBook(id: "bk_1", title: "새 제목", author: .clear, status: nil)

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "bookDetailChange")
        #expect(request.method == .patch)
        #expect(request.path == "/books/bk_1")
        #expect(request.header("Authorization") == "Bearer access-bookedit-111")
        let body = try Self.bodyObject(request)
        #expect(body["title"] as? String == "새 제목")
        #expect(body.keys.contains("author"))
        #expect(body["author"] is NSNull)
        #expect(body.keys.contains("status") == false)
        #expect(book.id == "bk_1")
        #expect(book.title == "새 제목")
        #expect(book.author == nil)
        #expect(book.status == .reading)

        await #expect(throws: APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")) {
            _ = try await service.updateBook(id: "bk_1", title: "데미안", author: .clear, status: nil)
        }
        #expect(fake.requests.count == 2)
    }

    @Test(
        "LIB-05 V26b updateBook(author: .set(\"김 작가\")) → 본문 author \"김 작가\" / 422 → APIError.server에 서버 message"
    )
    func updateSetsAuthorAndMapsValidation() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.bookJSON(title: "새 제목", author: #""김 작가""#, status: "reading")),
            .json(422, Self.errorJSON(code: "VALIDATION_FAILED", message: "제목은 100자까지 쓸 수 있어요")),
        ])
        let service = Self.service(fake)

        let book = try await service.updateBook(id: "bk_1", title: "새 제목", author: .set("김 작가"), status: nil)

        try #require(fake.requests.count == 1)
        let body = try Self.bodyObject(fake.requests[0])
        #expect(body["title"] as? String == "새 제목")
        #expect(body["author"] as? String == "김 작가")
        #expect(book.author == "김 작가")

        await #expect(
            throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "제목은 100자까지 쓸 수 있어요")
        ) {
            _ = try await service.updateBook(id: "bk_1", title: "새 제목", author: .set("김 작가"), status: nil)
        }
    }

    @Test(
        "LIB-06 V27 updateBook(title: nil, author: .keep, status: .finished) → 본문 {status: \"finished\"}만, title·author 키 없음 / .reading → {status: \"reading\"}"
    )
    func updateSendsStatusOnly() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.bookJSON(title: "아주 작은 습관의 힘", author: "null", status: "finished")),
            .json(200, Self.bookJSON(title: "아주 작은 습관의 힘", author: "null", status: "reading")),
        ])
        let service = Self.service(fake)

        let finished = try await service.updateBook(id: "bk_1", title: nil, author: .keep, status: .finished)

        try #require(fake.requests.count == 1)
        #expect(fake.requests[0].method == .patch)
        #expect(fake.requests[0].path == "/books/bk_1")
        let body = try Self.bodyObject(fake.requests[0])
        #expect(body["status"] as? String == "finished")
        #expect(body.keys.contains("title") == false)
        #expect(body.keys.contains("author") == false)
        #expect(body.count == 1)
        #expect(finished.status == .finished)

        let reading = try await service.updateBook(id: "bk_1", title: nil, author: .keep, status: .reading)

        try #require(fake.requests.count == 2)
        let readingBody = try Self.bodyObject(fake.requests[1])
        #expect(readingBody["status"] as? String == "reading")
        #expect(readingBody.count == 1)
        #expect(reading.status == .reading)
    }

    @Test(
        "LIB-05 V28 deleteBook(id:) → DELETE /books/{id}, 204 → 끝남 / 409 BOOK_HAS_OPEN_SESSION → APIError.server(409, BOOK_HAS_OPEN_SESSION)"
    )
    func deleteSendsDeleteAndMapsOpenSession() async throws {
        let fake = FakeTransport(replies: [
            .empty(204),
            .json(409, Self.errorJSON(code: "BOOK_HAS_OPEN_SESSION", message: "읽고 있는 세션이 있어요")),
        ])
        let service = Self.service(fake)

        try await service.deleteBook(id: "bk_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "bookDelete")
        #expect(request.method == .delete)
        #expect(request.path == "/books/bk_1")
        #expect(request.header("Authorization") == "Bearer access-bookedit-111")

        await #expect(
            throws: APIError.server(status: 409, code: "BOOK_HAS_OPEN_SESSION", message: "읽고 있는 세션이 있어요")
        ) {
            try await service.deleteBook(id: "bk_1")
        }
        #expect(fake.requests.count == 2)
    }

    @Test("LIB-05 V28b deleteBook 404 → APIError.server(status: 404)")
    func deleteMapsNotFound() async throws {
        let fake = FakeTransport(replies: [
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "책을 찾을 수 없어요"))
        ])
        let service = Self.service(fake)

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "책을 찾을 수 없어요")) {
            try await service.deleteBook(id: "bk_9")
        }
        #expect(fake.requests.count == 1)
        #expect(fake.requests[0].method == .delete)
        #expect(fake.requests[0].path == "/books/bk_9")
    }
}
