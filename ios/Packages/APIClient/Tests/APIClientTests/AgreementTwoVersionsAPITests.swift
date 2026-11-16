import APIClient
import Foundation
import Testing

@Suite
struct AgreementTwoVersionsAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-two-111", refreshToken: "refresh-two-111")

    /// 두 버전을 다르게 둬 서로 바뀌어 읽거나 보내지 않는지 본다.
    private static let expected = Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02")

    /// `POST /me/agreements` 200 본문(`GET /me`의 agreements와 같은 모양).
    private static let confirmedJSON = """
        { "agreedAt": "2026-11-16T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
        """

    /// 새 서버의 `GET /me` agreements.
    private static let newAgreementsJSON = """
        { "agreedAt": "2026-11-16T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
        """

    /// 옛 서버의 `GET /me` agreements: 나이 확인 시각과 AI 처리 버전이 있다.
    private static let oldAgreementsJSON = """
        {
          "ageConfirmedAt": "2026-11-13T09:00:00Z",
          "termsVersion": "2026-10-01",
          "privacyVersion": "2026-10-02",
          "aiProcessingVersion": "2026-11-13"
        }
        """

    /// `agreedAt` 없이 `ageConfirmedAt`만 있는 옛 서버 본문.
    private static let ageOnlyAgreementsJSON = """
        { "ageConfirmedAt": "2026-11-13T09:00:00Z", "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }
        """

    private static func meJSON(agreements: String) -> String {
        """
        {
          "agreements": \(agreements),
          "emailMasked": "ch***@example.com",
          "id": "usr_01HZXK",
          "onboarding": { "notificationAsked": false },
          "providers": ["apple"],
          "settings": { "hidePreview": false, "reviewEnabled": true, "reviewTime": null, "timeZone": null }
        }
        """
    }

    private static func appConfigJSON(agreements: String) -> String {
        """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": \(agreements),
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": 200,
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """
    }

    /// 요청 본문 JSON 객체의 키. 본문이 없거나 JSON 객체가 아니면 nil.
    private static func bodyKeys(_ body: Data?) -> Set<String>? {
        guard let body,
            let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        else {
            return nil
        }
        return Set(object.keys)
    }

    @Test(
        "AUTH-04 V12 APIService.confirmAgreements(_:) → POST /me/agreements 본문 키가 termsVersion, privacyVersion 둘뿐(ageConfirmed, aiProcessingVersion 없음), 값은 넘긴 값, 200 → 던지지 않음"
    )
    func confirmSendsOnlyTwoVersions() async throws {
        let fake = FakeTransport(replies: [.json(200, Self.confirmedJSON)])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        try await service.confirmAgreements(Agreements(termsVersion: "2026-10-01", privacyVersion: "2026-10-02"))

        let requests = fake.requests
        try #require(requests.count == 1)
        #expect(requests[0].method == .post)
        #expect(requests[0].path == "/me/agreements")
        #expect(Self.bodyKeys(requests[0].body) == ["termsVersion", "privacyVersion"])
        #expect(jsonString(requests[0].body, "termsVersion") == "2026-10-01")
        #expect(jsonString(requests[0].body, "privacyVersion") == "2026-10-02")
    }

    @Test(
        "AUTH-04 V12 APIService.me()에 GET /me agreements {agreedAt, termsVersion, privacyVersion} → me.agreements가 본문의 두 버전 / 대조군: ageConfirmedAt, aiProcessingVersion이 있는 옛 본문 → 같은 두 버전 / 대조군: agreedAt 없이 ageConfirmedAt만 → 같은 두 버전"
    )
    func meReadsOnlyTwoVersions() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.meJSON(agreements: Self.newAgreementsJSON)),
            .json(200, Self.meJSON(agreements: Self.oldAgreementsJSON)),
            .json(200, Self.meJSON(agreements: Self.ageOnlyAgreementsJSON)),
        ])
        let service = APIService(
            baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(tokens: Self.tokens), transport: fake)

        let fresh = try await service.me()
        #expect(fresh.agreements?.termsVersion == "2026-10-01")
        #expect(fresh.agreements?.privacyVersion == "2026-10-02")
        #expect(fresh.agreements == Self.expected)

        // 대조군: 옛 서버 본문(ageConfirmedAt, aiProcessingVersion)
        let old = try await service.me()
        #expect(old.agreements?.termsVersion == "2026-10-01")
        #expect(old.agreements?.privacyVersion == "2026-10-02")
        #expect(old.agreements == Self.expected)

        // 대조군: agreedAt 없이 ageConfirmedAt만
        let ageOnly = try await service.me()
        #expect(ageOnly.agreements?.termsVersion == "2026-10-01")
        #expect(ageOnly.agreements?.privacyVersion == "2026-10-02")
        #expect(ageOnly.agreements == Self.expected)

        #expect(fake.callCount == 3)
    }

    @Test(
        "AUTH-04 V12 APIService.appConfig()에 GET /app-config agreements {termsVersion, privacyVersion} → config.agreements가 본문의 두 버전 / 대조군: aiProcessingVersion이 있는 옛 본문 → 같은 두 버전"
    )
    func appConfigReadsOnlyTwoVersions() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                Self.appConfigJSON(agreements: #"{ "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" }"#)),
            .json(
                200,
                Self.appConfigJSON(
                    agreements:
                        #"{ "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02", "aiProcessingVersion": "2026-11-13" }"#
                )),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let fresh = try await service.appConfig()
        #expect(fresh.agreements.termsVersion == "2026-10-01")
        #expect(fresh.agreements.privacyVersion == "2026-10-02")
        #expect(fresh.agreements == Self.expected)

        // 대조군: 옛 서버 본문(aiProcessingVersion)
        let old = try await service.appConfig()
        #expect(old.agreements.termsVersion == "2026-10-01")
        #expect(old.agreements.privacyVersion == "2026-10-02")
        #expect(old.agreements == Self.expected)

        #expect(fake.callCount == 2)
    }

    @Test(
        "AUTH-04 V18 생성 타입 MeResponseAgreements를 JSONDecoder(.iso8601)로 읽음: {agreedAt, termsVersion, privacyVersion} 본문 → 성공, 같은 두 버전 / 대조군: agreedAt이 빠진 본문(ageConfirmedAt만) → 디코딩 에러"
    )
    func generatedAgreementsRequireAgreedAt() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        let decoded = try decoder.decode(
            Components.Schemas.MeResponseAgreements.self, from: Data(Self.newAgreementsJSON.utf8))
        #expect(decoded.termsVersion == "2026-10-01")
        #expect(decoded.privacyVersion == "2026-10-02")

        // 대조군: agreedAt이 빠지고 ageConfirmedAt만 있는 본문
        #expect(throws: DecodingError.self) {
            try decoder.decode(
                Components.Schemas.MeResponseAgreements.self, from: Data(Self.ageOnlyAgreementsJSON.utf8))
        }
    }
}
