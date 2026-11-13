import APIClient
import Foundation
import Testing

@Suite
struct LibraryAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-library-111", refreshToken: "refresh-library-111")

    private static let todayReviewJSON = """
        {
          "reviewId": "rvw_1",
          "highlight": {
            "id": "hl_9",
            "text": "작은 습관이 큰 차이를 만든다",
            "bookTitle": "아주 작은 습관의 힘",
            "page": 132,
            "savedAt": "2026-11-05T03:00:00Z"
          }
        }
        """

    private static func libraryJSON(todayReview: String, openSession: String = "null") -> String {
        """
        {
          "finishedBookCount": 4,
          "openSession": \(openSession),
          "pending": [
            {
              "type": "review", "sessionId": "ses_3", "bookTitle": "아주 작은 습관의 힘",
              "endedAt": "2026-11-08T00:30:00Z", "photoCount": 4, "remainingPhotoCount": 1
            },
            {
              "type": "action", "sessionId": "ses_2", "bookTitle": "데미안",
              "endedAt": "2026-11-07T12:00:00.250Z", "suggestionCount": 3
            }
          ],
          "pendingTotal": 2,
          "readingBookTotal": 1,
          "readingBooks": [
            {
              "id": "bk_1", "title": "아주 작은 습관의 힘", "author": null, "status": "reading",
              "highlightCount": 12, "createdAt": "2026-10-01T00:00:00Z", "lastReadAt": null
            }
          ],
          "recentHighlights": [
            { "id": "hl_9", "text": "작은 습관이 큰 차이를 만든다", "bookTitle": "아주 작은 습관의 힘", "page": 132 },
            { "id": "hl_8", "text": "새는 알에서 나오려고 투쟁한다", "bookTitle": "데미안", "page": null },
            { "id": "hl_7", "text": "옛 서버가 준 문장" }
          ],
          "todayReview": \(todayReview)
        }
        """
    }

    private static func date(_ text: String) throws -> Date {
        try Date(text, strategy: .iso8601)
    }

    @Test(
        "LIB-01 V19 APIService.library()에 GET /library 200 → 칸마다 응답 값이 Library로 바뀐다. 대조군: todayReview null → nil"
    )
    func libraryMapsAllSections() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.libraryJSON(todayReview: Self.todayReviewJSON)),
            .json(
                200,
                Self.libraryJSON(
                    todayReview: "null",
                    openSession:
                        #"{ "id": "ses_9", "bookId": "bk_1", "photoCount": 0, "startedAt": "2026-11-08T00:00:00Z" }"#
                )
            ),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let library = try await service.library()

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "libraryGet")
        #expect(requests[0].method == .get)
        #expect(requests[0].path == "/library")
        #expect(requests[0].header("Authorization") == "Bearer access-library-111")

        #expect(library.pendingTotal == 2)
        try #require(library.pending.count == 2)
        #expect(library.pending[0].sessionId == "ses_3")
        #expect(library.pending[0].kind == .review)
        #expect(library.pending[0].bookTitle == "아주 작은 습관의 힘")
        #expect(library.pending[0].endedAt == (try Self.date("2026-11-08T00:30:00Z")))
        #expect(library.pending[0].remainingPhotoCount == 1)
        #expect(library.pending[0].suggestionCount == nil)
        #expect(library.pending[1].sessionId == "ses_2")
        #expect(library.pending[1].kind == .action)
        #expect(library.pending[1].bookTitle == "데미안")
        #expect(library.pending[1].suggestionCount == 3)
        #expect(library.pending[1].remainingPhotoCount == nil)
        let actionEnded = try Self.date("2026-11-07T12:00:00Z")
        #expect(abs(library.pending[1].endedAt.timeIntervalSince(actionEnded) - 0.25) < 0.001)

        #expect(library.readingBookTotal == 1)
        #expect(
            library.readingBooks == [
                Library.ReadingBook(id: "bk_1", title: "아주 작은 습관의 힘", highlightCount: 12)
            ])

        #expect(
            library.todayReview
                == Library.TodayReview(
                    reviewId: "rvw_1",
                    highlight: Library.ReviewHighlight(
                        id: "hl_9",
                        text: "작은 습관이 큰 차이를 만든다",
                        bookTitle: "아주 작은 습관의 힘",
                        page: 132,
                        savedAt: try Self.date("2026-11-05T03:00:00Z")
                    )
                ))

        #expect(
            library.recentHighlights == [
                // QA10-09: 책 제목과 쪽. 쪽이 null이거나 칸이 없는 옛 응답은 nil
                Library.RecentHighlight(
                    id: "hl_9", text: "작은 습관이 큰 차이를 만든다", bookTitle: "아주 작은 습관의 힘", page: 132),
                Library.RecentHighlight(id: "hl_8", text: "새는 알에서 나오려고 투쟁한다", bookTitle: "데미안", page: nil),
                Library.RecentHighlight(id: "hl_7", text: "옛 서버가 준 문장"),
            ])
        #expect(library.finishedBookCount == 4)

        // 대조군: todayReview null(openSession은 있어도 읽힌다)
        let noReview = try await service.library()
        #expect(noReview.todayReview == nil)
        #expect(noReview.pending.count == 2)
    }

    @Test("LIB-01 V20 APIService.library()에 todayReview.highlight.page null → page nil")
    func libraryMapsMissingPage() async throws {
        let withoutPage = Self.todayReviewJSON.replacingOccurrences(of: "\"page\": 132", with: "\"page\": null")
        let fake = FakeTransport(replies: [.json(200, Self.libraryJSON(todayReview: withoutPage))])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let library = try await service.library()

        let review = try #require(library.todayReview)
        #expect(review.highlight.page == nil)
        #expect(review.highlight.bookTitle == "아주 작은 습관의 힘")
    }

    @Test("LIB-01 V25 APIService.library()가 연결 실패 → APIError.network / 500 → APIError.server(status: 500)")
    func libraryFailuresMapToAPIError() async throws {
        let fake = FakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(500, #"{ "code": "INTERNAL_ERROR", "message": "잠시 뒤에 다시 해 주세요" }"#),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await service.library()
        }
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            try await service.library()
        }
    }
}
