import APIClient
import Foundation
import Testing

/// 독서 취소(SEO-181)가 부르는 `POST /sessions/{id}/cancel`.
@Suite
struct SessionCancelAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-cancel-181", refreshToken: "refresh-cancel-181")

    private static func service(_ fake: FakeTransport) -> any SessionCancelAPI {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    @Test(
        "SEO-181 cancelSession(id: se_1) → POST /sessions/se_1/cancel, 본문 없음, 204 → 끝남 / 404 NOT_FOUND → APIError.server(404) / 연결 실패 → APIError.network"
    )
    func cancelPostsAndMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .empty(204),
            .json(404, #"{ "code": "NOT_FOUND", "message": "찾을 수 없어요" }"#),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.service(fake)

        try await service.cancelSession(id: "se_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "sessionCancel")
        #expect(request.method == .post)
        #expect(request.path == "/sessions/se_1/cancel")
        #expect(request.header("Authorization") == "Bearer access-cancel-181")
        #expect(request.body == nil || request.body?.isEmpty == true)

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            try await service.cancelSession(id: "se_1")
        }
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await service.cancelSession(id: "se_1")
        }
        #expect(fake.callCount == 3)
    }
}
