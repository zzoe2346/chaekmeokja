import APIClient
import Foundation
import Testing

@Suite
struct SecretLeakTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let oldTokens = Tokens(accessToken: "access-old-111", refreshToken: "refresh-old-111")
    private static let appleIdentityToken = "apple-identity-token-abc"

    /// 세 시나리오에서 쓴 모든 토큰 값.
    private static let secrets = [
        "access-old-111",
        "refresh-old-111",
        "access-new-222",
        "refresh-new-222",
        "access-login-111",
        "refresh-login-111",
        "apple-identity-token-abc",
    ]

    private static let meJSON = """
        {
          "id": "usr_01HZXK",
          "agreements": {
            "ageConfirmedAt": "2026-11-01T00:00:00Z",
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

    private static let loginJSON = """
        {
          "accessToken": "access-login-111",
          "expiresIn": 3600,
          "isNewUser": false,
          "refreshToken": "refresh-login-111",
          "user": {
            "emailMasked": "ch***@example.com",
            "id": "usr_01HZXK",
            "providers": ["apple"]
          }
        }
        """

    private static let unauthorizedJSON = #"{"code":"UNAUTHORIZED","message":"로그인이 필요해요"}"#
    private static let refreshInvalidJSON = #"{"code":"REFRESH_TOKEN_INVALID","message":"다시 로그인해 주세요"}"#
    private static let providerInvalidJSON = #"{"code":"PROVIDER_TOKEN_INVALID","message":"Apple 로그인을 다시 해 주세요"}"#

    private static let refreshJSON = """
        { "accessToken": "access-new-222", "expiresIn": 3600, "refreshToken": "refresh-new-222" }
        """

    /// 설명 문자열 중 토큰 값을 담은 것.
    private static func leaks(_ descriptions: [String]) -> [String] {
        descriptions.filter { description in
            secrets.contains { description.contains($0) }
        }
    }

    @Test(
        "IOS-16 V17 V6·V9·V14 시나리오 뒤 APIError·AuthEvent 값의 String(describing:) → 액세스 토큰과 리프레시 토큰 문자열을 포함하지 않는다"
    )
    func errorsAndEventsDoNotContainTokens() async throws {
        var errors: [APIError] = []
        var events: [AuthEvent] = []

        // V6: GET /me 401 UNAUTHORIZED, 갱신 200, 다시 보낸 GET /me 200
        let refreshFake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .json(200, Self.meJSON),
        ])
        let refreshService = APIService(
            baseURL: Self.baseURL,
            tokenStore: InMemoryTokenStore(tokens: Self.oldTokens),
            transport: refreshFake
        )
        let refreshRecorder = EventRecorder(refreshService.events)
        let refreshOutcome = await meOutcome(refreshService.client)
        #expect(refreshOutcome == .ok(id: "usr_01HZXK"))
        if case .failed(let error) = refreshOutcome {
            errors.append(error)
        }
        events += await refreshRecorder.settled()

        // V9: 갱신이 401 REFRESH_TOKEN_INVALID
        let loggedOutFake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(401, Self.refreshInvalidJSON),
        ])
        let loggedOutService = APIService(
            baseURL: Self.baseURL,
            tokenStore: InMemoryTokenStore(tokens: Self.oldTokens),
            transport: loggedOutFake
        )
        let loggedOutRecorder = EventRecorder(loggedOutService.events)
        let loggedOutOutcome = await meOutcome(loggedOutService.client)
        #expect(loggedOutOutcome == .failed(.loggedOut))
        if case .failed(let error) = loggedOutOutcome {
            errors.append(error)
        }
        let loggedOutEvents = await loggedOutRecorder.settled()
        #expect(loggedOutEvents == [.loggedOut])
        events += loggedOutEvents

        // V14: 로그인 200, 대조군 401 PROVIDER_TOKEN_INVALID
        let loginFake = FakeTransport(replies: [.json(200, Self.loginJSON)])
        let loginService = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: loginFake)
        let loginRecorder = EventRecorder(loginService.events)
        let loginFailure = await loginError(loginService, appleIdentityToken: Self.appleIdentityToken)
        #expect(loginFailure == nil)
        if let loginFailure {
            errors.append(loginFailure)
        }
        events += await loginRecorder.settled()

        let rejectingFake = FakeTransport(replies: [.json(401, Self.providerInvalidJSON)])
        let rejectingService = APIService(
            baseURL: Self.baseURL,
            tokenStore: InMemoryTokenStore(),
            transport: rejectingFake
        )
        let rejectingRecorder = EventRecorder(rejectingService.events)
        let rejected = await loginError(rejectingService, appleIdentityToken: Self.appleIdentityToken)
        let rejectedError = try #require(rejected)
        errors.append(rejectedError)
        events += await rejectingRecorder.settled()

        let errorDescriptions = errors.map { String(describing: $0) }
        let eventDescriptions = events.map { String(describing: $0) }
        #expect(errorDescriptions.count == 2)
        #expect(eventDescriptions.count == 1)
        #expect(Self.leaks(errorDescriptions) == [])
        #expect(Self.leaks(eventDescriptions) == [])
    }
}
