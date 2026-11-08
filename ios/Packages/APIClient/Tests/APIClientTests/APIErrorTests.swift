import APIClient
import Foundation
import OpenAPIRuntime
import Testing

@Suite
struct APIErrorTests {
    private static let serverURL = URL(string: "https://api.example.test/v1")!

    @Test("IOS-15 V13 409는 .server(409, BOOK_DUPLICATE), URLError는 .network, 에러 본문이 아닌 500은 .unexpected(500)")
    func errorsBecomeAPIError() async throws {
        let fake = FakeTransport(replies: [
            .json(409, #"{"code":"BOOK_DUPLICATE","message":"이미 있는 책이에요"}"#),
            .failure(URLError(.notConnectedToInternet)),
            .json(500, #"{"timestamp":"2026-11-08T00:00:00Z","error":"Internal Server Error"}"#),
        ])
        let client = Client(serverURL: Self.serverURL, transport: fake)

        // 409: 생성된 default 응답 → APIError.server
        let output = try await client.meMe()
        var converted: APIError?
        if case .default(let statusCode, let response) = output {
            converted = APIError.from(statusCode: statusCode, body: try response.body.json)
        }
        let conflict = try #require(converted)
        if case .server(let status, let code, let message) = conflict {
            #expect(status == 409)
            #expect(code == "BOOK_DUPLICATE")
            #expect(message == "이미 있는 책이에요")
        } else {
            Issue.record("409가 .server가 아니다: \(conflict)")
        }

        // 연결 실패: 전송이 URLError를 던짐 → APIError.network
        var networkError: APIError?
        do {
            _ = try await client.meMe()
        } catch {
            networkError = APIError.from(error)
        }
        let network = try #require(networkError)
        if case .network = network {
        } else {
            Issue.record("URLError가 .network가 아니다: \(network)")
        }

        // 대조군: 본문이 ErrorResponse가 아닌 500 → APIError.unexpected(status: 500)
        var unexpectedError: APIError?
        do {
            _ = try await client.meMe()
        } catch {
            unexpectedError = APIError.from(error)
        }
        let unexpected = try #require(unexpectedError)
        if case .unexpected(let status) = unexpected {
            #expect(status == 500)
        } else {
            Issue.record("ErrorResponse가 아닌 500이 .unexpected가 아니다: \(unexpected)")
        }

        #expect(fake.callCount == 3)
    }
}
