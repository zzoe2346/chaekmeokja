import APIClient
import Foundation
import Testing

@Suite
struct PhotoUploadAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-photo-444", refreshToken: "refresh-photo-444")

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

    private static let registerJSON = """
        {
          "photoId": "ph_1",
          "uploadUrl": "https://storage.example.test/photos/ph_1.jpg?X-Amz-Signature=abc",
          "uploadHeaders": { "Content-Type": "image/jpeg" },
          "expiresAt": "2026-11-09T03:15:00Z",
          "photo": { "photoId": "ph_1", "sessionId": "se_1", "shotOrder": 1, "pageNumber": null, "status": "registered" }
        }
        """

    @Test(
        "CAP-04 V29 registerPhoto → POST /sessions/se_1/photos, 헤더 Idempotency-Key, 본문 shotOrder·byteSize·blurScore·contentType image/jpeg. 201·200 둘 다 PhotoRegistration"
    )
    func registerPhotoSendsKeyAndBody() async throws {
        let fake = FakeTransport(replies: [.json(201, Self.registerJSON), .json(200, Self.registerJSON)])
        let service = Self.makeService(fake)
        let key = "6F9619FF-8B86-D011-B42D-00C04FC964FF"
        let request = PhotoRegisterRequest(shotOrder: 1, byteSize: 2_002, blurScore: 0.8)
        let expected = PhotoRegistration(
            photoId: "ph_1",
            uploadUrl: URL(string: "https://storage.example.test/photos/ph_1.jpg?X-Amz-Signature=abc")!,
            uploadHeaders: ["Content-Type": "image/jpeg"],
            expiresAt: Self.date("2026-11-09T03:15:00Z")
        )

        let created = try await service.registerPhoto(sessionId: "se_1", idempotencyKey: key, request: request)
        // 같은 키로 다시(서버가 앞 결과를 200으로 돌려줌)
        let replayed = try await service.registerPhoto(sessionId: "se_1", idempotencyKey: key, request: request)

        #expect(created == expected)
        #expect(replayed == expected)
        #expect(fake.callCount == 2)
        let sent = try #require(fake.requests.first)
        #expect(sent.method == .post)
        #expect(sent.path == "/sessions/se_1/photos")
        #expect(sent.header("Idempotency-Key") == key)
        #expect(sent.header("Authorization") == "Bearer access-photo-444")
        let body = try Self.bodyObject(sent)
        #expect((body["shotOrder"] as? NSNumber)?.intValue == 1)
        #expect((body["byteSize"] as? NSNumber)?.intValue == 2_002)
        #expect((body["blurScore"] as? NSNumber)?.doubleValue == 0.8)
        #expect(body["contentType"] as? String == "image/jpeg")
        #expect(body["pageNumber"] == nil || body["pageNumber"] is NSNull)
        #expect(body["replacesPhotoId"] == nil || body["replacesPhotoId"] is NSNull)
        #expect(fake.requests[1].header("Idempotency-Key") == key)
    }

    @Test(
        "CAP-04 V29 markUploaded → POST /photos/ph_1/uploaded, 202 → 성공. 대조군: 409 UPLOAD_NOT_FOUND → APIError.server(409)"
    )
    func markUploadedAccepts202() async throws {
        let fake = FakeTransport(replies: [
            .json(
                202,
                #"{ "photoId": "ph_1", "sessionId": "se_1", "shotOrder": 1, "pageNumber": null, "status": "uploaded" }"#
            ),
            .json(409, #"{ "code": "UPLOAD_NOT_FOUND", "message": "올라간 사진을 찾지 못했어요" }"#),
        ])
        let service = Self.makeService(fake)

        try await service.markUploaded(photoId: "ph_1")

        let sent = try #require(fake.requests.first)
        #expect(sent.method == .post)
        #expect(sent.path == "/photos/ph_1/uploaded")
        #expect(sent.header("Authorization") == "Bearer access-photo-444")

        // 대조군: 409
        await #expect(
            throws: APIError.server(status: 409, code: "UPLOAD_NOT_FOUND", message: "올라간 사진을 찾지 못했어요")
        ) {
            try await service.markUploaded(photoId: "ph_1")
        }
        #expect(fake.callCount == 2)
    }
}
