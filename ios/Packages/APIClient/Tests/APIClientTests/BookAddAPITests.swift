import APIClient
import Foundation
import Testing

@Suite
struct BookAddAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-book-111", refreshToken: "refresh-book-111")

    private static func bookJSON(author: String) -> String {
        """
        {
          "id": "bk_7", "title": "[책 제목]", "author": \(author), "status": "reading",
          "highlightCount": 0, "createdAt": "2026-11-09T00:00:00Z", "lastReadAt": null
        }
        """
    }

    private static func makeService(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    @Test(
        "LIB-03 V29 addBook(title: \"[책 제목]\", author: nil) → POST /books 본문 title \"[책 제목]\", author 키 없음. 201 → Book. 대조군: author가 있으면 본문에 author"
    )
    func addBookOmitsAuthorWhenNil() async throws {
        let fake = FakeTransport(replies: [
            .json(201, Self.bookJSON(author: "null")),
            .json(201, Self.bookJSON(author: #""제임스 클리어""#)),
        ])
        let service = Self.makeService(fake)

        let book = try await service.addBook(title: "[책 제목]", author: nil)

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "bookAdd")
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/books")
        #expect(requests[0].header("Authorization") == "Bearer access-book-111")
        let body = try Self.bodyObject(requests[0])
        #expect(body["title"] as? String == "[책 제목]")
        #expect(body.keys.contains("author") == false)
        #expect(book.id == "bk_7")
        #expect(book.title == "[책 제목]")
        #expect(book.author == nil)
        #expect(book.highlightCount == 0)

        // 대조군: 저자가 있음
        let withAuthor = try await service.addBook(title: "[책 제목]", author: "제임스 클리어")

        try #require(fake.requests.count == 2)
        let authorBody = try Self.bodyObject(fake.requests[1])
        #expect(authorBody["title"] as? String == "[책 제목]")
        #expect(authorBody["author"] as? String == "제임스 클리어")
        #expect(withAuthor.author == "제임스 클리어")
    }

    @Test("LIB-03 V31 409 BOOK_DUPLICATE → APIError.server(409, BOOK_DUPLICATE)")
    func duplicateThrowsServerError() async throws {
        let fake = FakeTransport(replies: [
            .json(409, #"{ "code": "BOOK_DUPLICATE", "message": "같은 책이 이미 있어요", "details": null }"#)
        ])
        let service = Self.makeService(fake)

        await #expect(throws: APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }
        #expect(fake.callCount == 1)
    }

    @Test("LIB-03 V33 422 → APIError.server에 서버 message / 연결 실패 → APIError.network(.notConnectedToInternet)")
    func validationAndOfflineErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(
                422,
                #"{ "code": "VALIDATION_FAILED", "message": "제목은 100자까지 쓸 수 있어요", "details": null }"#
            ),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.makeService(fake)

        await #expect(
            throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "제목은 100자까지 쓸 수 있어요")
        ) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }
    }
}
