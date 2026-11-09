import APIClient
import Foundation
import Testing

@Suite
struct ActionDeleteAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-delete-111", refreshToken: "refresh-delete-111")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    @Test("MY-09 V9 ActionsAPI.deleteAction(id:) → DELETE /actions/{id}, 본문 없음, 204 → 끝남")
    func deleteSendsDelete() async throws {
        let fake = FakeTransport(replies: [.empty(204)])
        let service = Self.service(fake)

        try await service.deleteAction(id: "act_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "actionDelete")
        #expect(request.method == .delete)
        #expect(request.path == "/actions/act_1")
        #expect(request.header("Authorization") == "Bearer access-delete-111")
        #expect(request.body == nil || request.body?.isEmpty == true)
    }

    @Test(
        "MY-09 V10 ActionsAPI.restoreAction(id:) → POST /actions/{id}/restore, 200 → Action / 410 RESTORE_EXPIRED → APIError.server(status: 410, code: \"RESTORE_EXPIRED\") / 연결 실패 → APIError.network"
    )
    func restoreSendsPostAndMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {
                  "id": "act_1", "content": "오늘 2분만 읽기", "status": "todo",
                  "savedAt": "2026-11-07T03:00:00Z", "doneAt": null,
                  "sources": [
                    { "highlightId": "hl_1", "text": "작은 습관이 큰 차이를 만든다", "bookTitle": "아주 작은 습관의 힘",
                      "page": 132, "deleted": false }
                  ]
                }
                """
            ),
            .json(410, Self.errorJSON(code: "RESTORE_EXPIRED", message: "되돌릴 수 있는 시간이 지났어요")),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let service = Self.service(fake)

        let restored = try await service.restoreAction(id: "act_1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "actionRestore")
        #expect(request.method == .post)
        #expect(request.path == "/actions/act_1/restore")
        #expect(request.header("Authorization") == "Bearer access-delete-111")
        #expect(
            restored
                == Action(
                    id: "act_1", content: "오늘 2분만 읽기", status: .todo,
                    savedAt: Self.date("2026-11-07T03:00:00Z"), doneAt: nil,
                    sources: [
                        ActionSource(
                            highlightId: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132,
                            bookTitle: "아주 작은 습관의 힘", deleted: false)
                    ]))

        // 410
        await #expect(
            throws: APIError.server(status: 410, code: "RESTORE_EXPIRED", message: "되돌릴 수 있는 시간이 지났어요")
        ) {
            _ = try await service.restoreAction(id: "act_1")
        }

        // 연결 실패
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.restoreAction(id: "act_1")
        }
    }

    @Test(
        "MY-09 V13 ActionsAPI.deleteAction 404 → APIError.server(status: 404) / 연결 실패 → APIError.network / V13b 500 → APIError.server(status: 500)"
    )
    func deleteMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "찾을 수 없어요")),
            .failure(URLError(.notConnectedToInternet)),
            .json(500, Self.errorJSON(code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")),
        ])
        let service = Self.service(fake)

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            try await service.deleteAction(id: "act_1")
        }
        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await service.deleteAction(id: "act_1")
        }
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            try await service.deleteAction(id: "act_1")
        }

        #expect(fake.requests.count == 3)
        #expect(fake.requests.allSatisfy { $0.method == .delete && $0.path == "/actions/act_1" })
    }
}
