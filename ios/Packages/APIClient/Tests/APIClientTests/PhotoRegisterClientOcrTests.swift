import APIClient
import Foundation
import Testing

@Suite
struct PhotoRegisterClientOcrTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-ocr-555", refreshToken: "refresh-ocr-555")

    private static func makeService(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static let registerJSON = """
        {
          "photoId": "ph_1",
          "uploadUrl": "https://storage.example.test/photos/ph_1.jpg?X-Amz-Signature=abc",
          "uploadHeaders": { "Content-Type": "image/jpeg" },
          "expiresAt": "2026-11-09T03:15:00Z",
          "photo": { "photoId": "ph_1", "sessionId": "se_1", "shotOrder": 1, "pageNumber": null, "status": "registered" }
        }
        """

    /// 다시 인코딩하면 모양이 바뀌는 원문(0.1000 → 0.1, 1.50E-2 → 0.015).
    private static let rawClientOcr = #"{"version":1,"x":0.1000,"lines":[],"y":1.50E-2}"#

    @Test(
        "CAP-07 V19 registerPhoto에 clientOcr 바이트 → 본문 clientOcr가 그 객체, 받은 바이트 그대로(다시 인코딩 안 함) / nil → 본문에 clientOcr 키 없음"
    )
    func registerPhotoSendsClientOcrBytesAsIs() async throws {
        let fake = FakeTransport(replies: [.json(201, Self.registerJSON), .json(201, Self.registerJSON)])
        let service = Self.makeService(fake)
        let raw = Data(Self.rawClientOcr.utf8)
        let request = PhotoRegisterRequest(shotOrder: 1, byteSize: 2_002, blurScore: 0.8, clientOcr: raw)

        _ = try await service.registerPhoto(
            sessionId: "se_1", idempotencyKey: "6F9619FF-8B86-D011-B42D-00C04FC964FF", request: request)

        let sent = try #require(fake.requests.first)
        #expect(sent.path == "/sessions/se_1/photos")
        let body = try Self.bodyObject(sent)
        let clientOcr = try #require(body["clientOcr"] as? [String: Any])
        #expect((clientOcr["version"] as? NSNumber)?.intValue == 1)
        #expect((clientOcr["x"] as? NSNumber)?.doubleValue == 0.1)
        #expect((clientOcr["y"] as? NSNumber)?.doubleValue == 0.015)
        #expect((clientOcr["lines"] as? [Any])?.isEmpty == true)
        #expect((body["shotOrder"] as? NSNumber)?.intValue == 1)
        #expect((body["byteSize"] as? NSNumber)?.intValue == 2_002)
        let bodyData = try #require(sent.body)
        let bodyText = try #require(String(data: bodyData, encoding: .utf8))
        #expect(bodyText.contains(Self.rawClientOcr))

        // 대조: clientOcr nil
        let plain = PhotoRegisterRequest(shotOrder: 2, byteSize: 2_002, blurScore: 0.8)
        _ = try await service.registerPhoto(
            sessionId: "se_1", idempotencyKey: "7A9619FF-8B86-D011-B42D-00C04FC964FF", request: plain)

        #expect(fake.callCount == 2)
        let plainBody = try Self.bodyObject(fake.requests[1])
        #expect(plainBody.keys.contains("clientOcr") == false)
        #expect((plainBody["shotOrder"] as? NSNumber)?.intValue == 2)
    }
}
