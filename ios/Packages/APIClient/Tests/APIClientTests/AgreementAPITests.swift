import APIClient
import Foundation
import Testing

@Suite
struct AgreementAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-agree-111", refreshToken: "refresh-agree-111")

    private static let confirmedJSON = """
        { "ageConfirmedAt": "2026-11-09T00:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
        """

    private static let validationJSON = """
        { "code": "VALIDATION_FAILED", "message": "약관 버전이 지금 버전과 달라요" }
        """

    @Test(
        "AUTH-04 V12 APIService.confirmAgreements(_:) → POST /me/agreements 본문 ageConfirmed: true, termsVersion, privacyVersion이 넘긴 값, 200 → 던지지 않음"
    )
    func confirmSendsAgeAndVersions() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.confirmedJSON)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        try await service.confirmAgreements(Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"))

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].operationID == "agreementConfirm")
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/me/agreements")
        #expect(requests[0].header("Authorization") == "Bearer access-agree-111")
        #expect(jsonBool(requests[0].body, "ageConfirmed") == true)
        #expect(jsonString(requests[0].body, "termsVersion") == "2026-10-01")
        #expect(jsonString(requests[0].body, "privacyVersion") == "2026-10-02")
    }

    @Test(
        "AUTH-04 V13 APIService.confirmAgreements(_:)에 POST /me/agreements 422 → APIError.server(status: 422), 다시 보내지 않음"
    )
    func confirm422ThrowsServerError() async throws {
        let fake = FakeTransport(replies: [.json(422, Self.validationJSON)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        await #expect(
            throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "약관 버전이 지금 버전과 달라요")
        ) {
            try await service.confirmAgreements(
                Agreements(termsVersion: "2026-09-01", privacyVersion: "2026-09-01"))
        }
        #expect(fake.callCount == 1)
    }
}
