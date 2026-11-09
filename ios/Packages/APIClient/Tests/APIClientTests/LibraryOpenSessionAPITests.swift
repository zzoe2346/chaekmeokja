import APIClient
import Foundation
import Testing

@Suite
struct LibraryOpenSessionAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-open-111", refreshToken: "refresh-open-111")

    private static func libraryJSON(openSession: String) -> String {
        """
        {
          "finishedBookCount": 0,
          "openSession": \(openSession),
          "pending": [],
          "pendingTotal": 0,
          "readingBookTotal": 1,
          "readingBooks": [
            {
              "id": "bk_1", "title": "[책 제목]", "author": null, "status": "reading",
              "highlightCount": 0, "createdAt": "2026-10-01T00:00:00Z", "lastReadAt": null
            }
          ],
          "recentHighlights": [],
          "todayReview": null
        }
        """
    }

    @Test("SES-01 V9 APIService.library()에 openSession.id \"se_o\" → Library.openSession / openSession null → nil")
    func libraryReadsOpenSession() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.libraryJSON(
                    openSession:
                        #"{ "id": "se_o", "bookId": "bk_1", "photoCount": 2, "startedAt": "2026-11-09T01:00:00Z" }"#
                )
            ),
            .json(200, Self.libraryJSON(openSession: "null")),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let withOpen = try await service.library()
        #expect(
            withOpen.openSession
                == OpenSession(
                    id: "se_o",
                    bookId: "bk_1",
                    startedAt: try Date("2026-11-09T01:00:00Z", strategy: .iso8601),
                    photoCount: 2
                ))

        let withoutOpen = try await service.library()
        #expect(withoutOpen.openSession == nil)
    }
}
