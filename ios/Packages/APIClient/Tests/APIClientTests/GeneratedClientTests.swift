import APIClient
import Foundation
import HTTPTypes
import OpenAPIRuntime
import Testing

@Suite
struct GeneratedClientTests {
    private static let serverURL = URL(string: "https://api.example.test/v1")!

    private static let meJSON = """
        {
          "id": "usr_01HZXK",
          "agreements": {
            "ageConfirmedAt": "2026-11-01T00:00:00Z",
            "agreedAt": "2026-11-01T00:00:00Z",
            "privacyVersion": "2026-10-30",
            "termsVersion": "2026-10-30"
          },
          "emailMasked": "ch***@example.com",
          "onboarding": { "notificationAsked": false },
          "providers": ["apple"],
          "settings": {
            "hidePreview": false,
            "reviewEnabled": true,
            "reviewTime": "21:00",
            "timeZone": "Asia/Seoul"
          }
        }
        """

    private static let meJSONWithoutID = """
        {
          "agreements": {
            "ageConfirmedAt": "2026-11-01T00:00:00Z",
            "agreedAt": "2026-11-01T00:00:00Z",
            "privacyVersion": "2026-10-30",
            "termsVersion": "2026-10-30"
          },
          "emailMasked": "ch***@example.com",
          "onboarding": { "notificationAsked": false },
          "providers": ["apple"],
          "settings": {
            "hidePreview": false,
            "reviewEnabled": true,
            "reviewTime": "21:00",
            "timeZone": "Asia/Seoul"
          }
        }
        """

    @Test("IOS-11 V2 GET /me가 200과 사용자 JSON이면 meMe()가 .ok와 같은 id를 내고, id가 빠지면 에러를 던진다")
    func meMeDecodesUser() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.meJSON)])
        let client = Client(serverURL: Self.serverURL, transport: fake)

        let output = try await client.meMe()

        guard case .ok(let ok) = output else {
            Issue.record("meMe()가 .ok가 아니다: \(output)")
            return
        }
        let me = try ok.body.json
        #expect(me.id == "usr_01HZXK")

        let requests = fake.requests
        #expect(requests.count == 1)
        #expect(requests.first?.method == .get)
        #expect(requests.first?.path == "/me")
        #expect(requests.first?.operationID == "meMe")

        // 대조군: 필수 칸 id가 빠진 JSON
        let missingID = FakeTransport(replies: [.json(200, Self.meJSONWithoutID)])
        let controlClient = Client(serverURL: Self.serverURL, transport: missingID)

        await #expect(throws: (any Error).self) {
            let output = try await controlClient.meMe()
            _ = try output.ok.body.json
        }
        #expect(missingID.callCount == 1)
    }
}
