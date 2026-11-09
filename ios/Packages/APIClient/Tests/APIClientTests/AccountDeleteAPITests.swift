import APIClient
import Foundation
import Testing

@Suite
struct AccountDeleteAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-delete-111", refreshToken: "refresh-delete-111")
    private static let reasonText = "너무 바빠요"

    private static let unauthorizedJSON = #"{"code":"UNAUTHORIZED","message":"로그인이 필요해요"}"#
    private static let refreshInvalidJSON = #"{"code":"REFRESH_TOKEN_INVALID","message":"다시 로그인해 주세요"}"#
    private static let serverErrorJSON = #"{"code":"INTERNAL_ERROR","message":"잠시 뒤에 다시 해 주세요"}"#
    private static let validationJSON = #"{"code":"VALIDATION_FAILED","message":"사유가 너무 길어요"}"#

    private static func appConfigJSON(deletionReasonMaxLength: Int) -> String {
        """
        {
          "minSupportedVersion": "1.2.0", "latestVersion": "1.3.0", "updateMessage": null,
          "agreements": { "termsVersion": "2026-10-01", "privacyVersion": "2026-10-02" },
          "policies": {
            "maxPhotosPerSession": 50, "thumbnailSeconds": 2.5, "maxActionSuggestions": 3, "maxRegenerations": 3,
            "manualTextMaxLength": 500, "actionContentMaxLength": 200, "actionRestoreSeconds": 600,
            "reviewPollMs": 2000, "localPhotoCacheDays": 30, "localPhotoCacheMB": 500,
            "reviewTimeStepMinutes": 30, "deletionReasonMaxLength": \(deletionReasonMaxLength),
            "bookTitleMaxLength": 77, "bookAuthorMaxLength": 66, "reviewManualTextsMax": 10,
            "highlightEditMaxLength": 2000
          }
        }
        """
    }

    private static func service(_ fake: FakeTransport, store: InMemoryTokenStore? = nil) -> APIService {
        APIService(
            baseURL: baseURL, tokenStore: store ?? InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    private static func bodyObject(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func reasonObject(_ request: RecordedRequest) throws -> [String: Any] {
        let body = try bodyObject(request)
        return try #require(body["reason"] as? [String: Any])
    }

    @Test(
        """
        SET-05 V22 AccountDeleteAPI.deleteAccount(reason: nil) → DELETE /me 본문 {"confirm": "DELETE"}, \
        reason 키 없음, 202 → 에러 없음
        """
    )
    func deleteWithoutReasonSendsOnlyConfirm() async throws {
        let fake = FakeTransport(replies: [.empty(202)])
        let api: any AccountDeleteAPI = Self.service(fake)

        try await api.deleteAccount(reason: nil)

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.method == .delete)
        #expect(request.path == "/me")
        #expect(request.header("Authorization") == "Bearer access-delete-111")
        let body = try Self.bodyObject(request)
        #expect(Set(body.keys) == ["confirm"])
        #expect(body["confirm"] as? String == "DELETE")
    }

    @Test(
        """
        SET-05 V23 reason privacy → 본문 reason {code: "privacy"}, text 키 없음 / other와 "너무 바빠요" → \
        {code: "other", text: "너무 바빠요"} / other만 → {code: "other"}
        """
    )
    func deleteSendsReasonKeys() async throws {
        let fake = FakeTransport(replies: [.empty(202), .empty(202), .empty(202)])
        let api: any AccountDeleteAPI = Self.service(fake)

        try await api.deleteAccount(reason: DeletionReason(code: "privacy"))
        try await api.deleteAccount(reason: DeletionReason(code: "other", text: "너무 바빠요"))
        try await api.deleteAccount(reason: DeletionReason(code: "other"))

        try #require(fake.requests.count == 3)

        let privacyBody = try Self.bodyObject(fake.requests[0])
        #expect(Set(privacyBody.keys) == ["confirm", "reason"])
        #expect(privacyBody["confirm"] as? String == "DELETE")
        let privacy = try Self.reasonObject(fake.requests[0])
        #expect(Set(privacy.keys) == ["code"])
        #expect(privacy["code"] as? String == "privacy")

        let otherWithText = try Self.reasonObject(fake.requests[1])
        #expect(Set(otherWithText.keys) == ["code", "text"])
        #expect(otherWithText["code"] as? String == "other")
        #expect(otherWithText["text"] as? String == "너무 바빠요")

        let otherOnly = try Self.reasonObject(fake.requests[2])
        #expect(Set(otherOnly.keys) == ["code"])
        #expect(otherOnly["code"] as? String == "other")

        #expect(fake.requests.map(\.path) == ["/me", "/me", "/me"])
        #expect(fake.requests.map(\.method) == [.delete, .delete, .delete])
    }

    @Test("SET-05 V24 /app-config의 deletionReasonMaxLength 5 → AppConfig.deletionReasonMaxLength 5 / 200 → 200")
    func appConfigReadsDeletionReasonMaxLength() async throws {
        let fake = FakeTransport(replies: [
            .json(200, Self.appConfigJSON(deletionReasonMaxLength: 5)),
            .json(200, Self.appConfigJSON(deletionReasonMaxLength: 200)),
        ])
        let service = APIService(baseURL: Self.baseURL, tokenStore: InMemoryTokenStore(), transport: fake)

        let five = try await service.appConfig()
        let twoHundred = try await service.appConfig()

        #expect(five.deletionReasonMaxLength == 5)
        #expect(twoHundred.deletionReasonMaxLength == 200)
    }

    @Test("SET-05 V26 AccountDeleteAPI.discardTokens() → 저장한 토큰 없음, 서버 요청 0번")
    func discardTokensClearsStoreWithoutRequest() async throws {
        let fake = FakeTransport(replies: [])
        let store = InMemoryTokenStore(tokens: Self.tokens)
        let api: any AccountDeleteAPI = Self.service(fake, store: store)
        try #require(store.load() == Self.tokens)

        api.discardTokens()

        #expect(store.load() == nil)
        #expect(fake.requests.isEmpty)
    }

    @Test(
        """
        SET-05 V27 DELETE /me 연결 실패 → APIError.network(.notConnectedToInternet) / 500 → APIError.server(status: 500) / \
        422 → APIError.server에 서버 message. 토큰 그대로
        """
    )
    func deleteFailuresMapToAPIError() async throws {
        let fake = FakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(500, Self.serverErrorJSON),
            .json(422, Self.validationJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.tokens)
        let api: any AccountDeleteAPI = Self.service(fake, store: store)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            try await api.deleteAccount(reason: DeletionReason(code: "privacy"))
        }
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            try await api.deleteAccount(reason: DeletionReason(code: "privacy"))
        }
        await #expect(throws: APIError.server(status: 422, code: "VALIDATION_FAILED", message: "사유가 너무 길어요")) {
            try await api.deleteAccount(reason: DeletionReason(code: "privacy"))
        }

        #expect(fake.requests.count == 3)
        #expect(store.load() == Self.tokens)
    }

    @Test("SET-05 V28 DELETE /me 401에 갱신도 401 REFRESH_TOKEN_INVALID → APIError.loggedOut")
    func deleteAfterRefreshFailureIsLoggedOut() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(401, Self.refreshInvalidJSON),
        ])
        let api: any AccountDeleteAPI = Self.service(fake)

        await #expect(throws: APIError.loggedOut) {
            try await api.deleteAccount(reason: nil)
        }
        #expect(fake.requests.map(\.operationID) == ["meDelete", "authRefresh"])
    }

    @Test(
        """
        SET-05 V30 사유 글 "너무 바빠요"로 202·500·422 → 받은 오류와 DeletionReason의 String(describing:)에 \
        "너무 바빠요" 없음. 대조군: 요청 본문에는 있음
        """
    )
    func reasonTextStaysOutOfDescriptions() async throws {
        let fake = FakeTransport(replies: [
            .empty(202),
            .json(500, Self.serverErrorJSON),
            .json(422, Self.validationJSON),
        ])
        let api: any AccountDeleteAPI = Self.service(fake)
        let reason = DeletionReason(code: "other", text: Self.reasonText)
        var descriptions: [String] = [String(describing: reason)]

        try await api.deleteAccount(reason: reason)
        for _ in 0..<2 {
            do {
                try await api.deleteAccount(reason: reason)
                Issue.record("DELETE /me가 실패하지 않았다")
            } catch {
                descriptions.append(String(describing: error))
            }
        }

        #expect(descriptions.count == 3)
        #expect(descriptions.filter { $0.contains(Self.reasonText) } == [])

        // 대조군: 세 요청 본문 모두에 사유 글이 있다
        try #require(fake.requests.count == 3)
        for request in fake.requests {
            let sent = try Self.reasonObject(request)
            #expect(sent["text"] as? String == Self.reasonText)
        }
    }
}
