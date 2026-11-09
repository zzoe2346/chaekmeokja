import APIClient
import Foundation
import Testing

@Suite
struct DeviceUnregisterTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-unregister-111", refreshToken: "refresh-unregister-111")

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    @Test(
        "SET-04 V16 DeviceUnregisterAPI.unregisterDevice(id: \"D1\") → DELETE /me/devices/D1, 204 → 에러 없음 / 404 → APIError.server(status: 404) / 500 → APIError.server(status: 500)"
    )
    func unregisterSendsDeleteAndMapsErrors() async throws {
        let fake = FakeTransport(replies: [
            .empty(204),
            .json(404, Self.errorJSON(code: "NOT_FOUND", message: "찾을 수 없어요")),
            .json(500, Self.errorJSON(code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")),
        ])
        let service = Self.service(fake)
        let api: any DeviceUnregisterAPI = service

        try await api.unregisterDevice(id: "D1")

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.method == .delete)
        #expect(request.path == "/me/devices/D1")
        #expect(request.header("Authorization") == "Bearer access-unregister-111")
        #expect(request.body == nil || request.body?.isEmpty == true)

        // 404
        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            try await api.unregisterDevice(id: "D1")
        }

        // 500
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            try await api.unregisterDevice(id: "D1")
        }
        #expect(fake.requests.count == 3)
        #expect(fake.requests.map(\.path) == ["/me/devices/D1", "/me/devices/D1", "/me/devices/D1"])
    }
}
