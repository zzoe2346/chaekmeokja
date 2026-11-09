import APIClient
import Foundation
import Testing

@Suite
struct BookAddDuplicateAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-book-222", refreshToken: "refresh-book-222")

    private static func makeService(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    @Test(
        "LIB-03 V32 409 BOOK_DUPLICATE, details.bookId \"bk_1\" → BookAddError.duplicate(existingBookId: \"bk_1\"). 대조군: details {} / bookId가 문자열 아님 → APIError.server(409, BOOK_DUPLICATE) / 409 다른 code에 bookId → APIError.server"
    )
    func duplicateWithBookIdThrowsBookAddError() async throws {
        let fake = FakeTransport(replies: [
            .json(
                409,
                #"{ "code": "BOOK_DUPLICATE", "message": "같은 책이 이미 있어요", "details": { "bookId": "bk_1" } }"#
            ),
            .json(409, #"{ "code": "BOOK_DUPLICATE", "message": "같은 책이 이미 있어요", "details": {} }"#),
            .json(409, #"{ "code": "BOOK_DUPLICATE", "message": "같은 책이 이미 있어요", "details": { "bookId": 7 } }"#),
            .json(409, #"{ "code": "CONFLICT", "message": "충돌이 났어요", "details": { "bookId": "bk_1" } }"#),
        ])
        let service = Self.makeService(fake)

        await #expect(throws: BookAddError.duplicate(existingBookId: "bk_1")) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }

        // 대조군: details에 bookId 없음
        await #expect(throws: APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }

        // 대조군: bookId가 문자열이 아님
        await #expect(throws: APIError.server(status: 409, code: "BOOK_DUPLICATE", message: "같은 책이 이미 있어요")) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }

        // 대조군: 409의 다른 code
        await #expect(throws: APIError.server(status: 409, code: "CONFLICT", message: "충돌이 났어요")) {
            _ = try await service.addBook(title: "데미안", author: nil)
        }

        #expect(fake.callCount == 4)
    }
}
