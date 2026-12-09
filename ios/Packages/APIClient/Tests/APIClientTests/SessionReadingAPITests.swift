import APIClient
import Foundation
import Testing

@Suite
struct SessionReadingAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-reading-444", refreshToken: "refresh-reading-444")

    private static func makeService(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func sessionJSON(status: String, endedAt: String?, photoCount: Int) -> String {
        let endedJSON = endedAt.map { "\"\($0)\"" } ?? "null"
        let reasonJSON = endedAt == nil ? "null" : "\"user\""
        let secondsJSON = endedAt == nil ? "null" : "1800"
        return """
            { "id": "se_1", "bookId": "bk_1", "status": "\(status)",
              "startedAt": "2026-11-09T09:30:00Z", "endedAt": \(endedJSON), "endedReason": \(reasonJSON),
              "readSeconds": \(secondsJSON), "photoCount": \(photoCount), "scan": false }
            """
    }

    @Test("SES-03 V15 GET /sessions/se_1 200 status reviewing, photoCount 2 → ReadingSession(.reviewing, 2)")
    func sessionGetsById() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.sessionJSON(status: "reviewing", endedAt: "2026-11-09T10:00:00Z", photoCount: 2))
        ])
        let service = Self.makeService(fake)

        let session = try await service.session(id: "se_1")

        let request = try #require(fake.requests.first)
        #expect(fake.callCount == 1)
        #expect(request.method == .get)
        #expect(request.path == "/sessions/se_1")
        #expect(request.header("Authorization") == "Bearer access-reading-444")
        #expect(
            session
                == ReadingSession(
                    id: "se_1",
                    bookId: "bk_1",
                    status: .reviewing,
                    startedAt: Self.date("2026-11-09T09:30:00Z"),
                    endedAt: Self.date("2026-11-09T10:00:00Z"),
                    photoCount: 2
                ))
    }

    @Test(
        "SES-03 V16 endSession(endedAt 10:00:00) → POST /sessions/se_1/end 본문 endedAt \"2026-11-09T10:00:00Z\", 200 reviewing → .reviewing"
    )
    func endSessionPostsEndedAt() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.sessionJSON(status: "reviewing", endedAt: "2026-11-09T10:00:00Z", photoCount: 1))
        ])
        let service = Self.makeService(fake)

        let session = try await service.endSession(id: "se_1", endedAt: Self.date("2026-11-09T10:00:00Z"))

        let request = try #require(fake.requests.first)
        #expect(fake.callCount == 1)
        #expect(request.method == .post)
        #expect(request.path == "/sessions/se_1/end")
        #expect(request.header("Authorization") == "Bearer access-reading-444")
        let body = try Self.bodyObject(request)
        #expect(body["endedAt"] as? String == "2026-11-09T10:00:00Z")
        #expect(session.status == .reviewing)
        #expect(session.endedAt == Self.date("2026-11-09T10:00:00Z"))
        #expect(session.photoCount == 1)
    }

    @Test("SES-03 V17 endSession 연결 실패 → APIError.network, 같은 endedAt으로 다시 → 본문 endedAt 둘 다 10:00:00Z")
    func endSessionRetrySendsSameEndedAt() async throws {
        let fake = FakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(200, Self.sessionJSON(status: "done", endedAt: "2026-11-09T10:00:00Z", photoCount: 0)),
        ])
        let service = Self.makeService(fake)
        let endedAt = Self.date("2026-11-09T10:00:00Z")

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.endSession(id: "se_1", endedAt: endedAt)
        }
        let session = try await service.endSession(id: "se_1", endedAt: endedAt)

        #expect(fake.callCount == 2)
        let sent = try fake.requests.map { try Self.bodyObject($0)["endedAt"] as? String }
        #expect(sent == ["2026-11-09T10:00:00Z", "2026-11-09T10:00:00Z"])
        #expect(session.status == .done)
    }

    @Test("SES-03 V74 POST /sessions/se_1/end 404 → APIError.server(404). 대조군: 500 → APIError.server(500)")
    func endSessionNotFound() async throws {
        let fake = FakeTransport(replies: [
            .json(404, #"{ "code": "NOT_FOUND", "message": "찾을 수 없어요" }"#),
            .json(500, #"{ "code": "INTERNAL", "message": "잠시 뒤에 다시 해 주세요" }"#),
        ])
        let service = Self.makeService(fake)
        let endedAt = Self.date("2026-11-09T10:00:00Z")

        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            _ = try await service.endSession(id: "se_1", endedAt: endedAt)
        }
        // 대조군: 500
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")) {
            _ = try await service.endSession(id: "se_1", endedAt: endedAt)
        }
        #expect(fake.callCount == 2)
    }
}
