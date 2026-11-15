import APIClient
import Foundation
import Testing

@Suite
struct TokenRefreshTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let oldTokens = Tokens(accessToken: "access-old-111", refreshToken: "refresh-old-111")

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

    private static let unauthorizedJSON = #"{"code":"UNAUTHORIZED","message":"로그인이 필요해요"}"#

    private static let refreshJSON = """
        { "accessToken": "access-new-222", "expiresIn": 3600, "refreshToken": "refresh-new-222" }
        """

    private static let thirdRefreshJSON = """
        { "accessToken": "access-third-333", "expiresIn": 3600, "refreshToken": "refresh-third-333" }
        """

    private static let photoJSON = """
        {
          "expiresAt": "2026-11-08T01:00:00Z",
          "photo": {
            "pageNumber": null,
            "photoId": "pho_01",
            "sessionId": "ses_01",
            "shotOrder": 1,
            "status": "PENDING"
          },
          "photoId": "pho_01",
          "uploadHeaders": { "Content-Type": "image/jpeg" },
          "uploadUrl": "https://storage.example.test/upload/pho_01"
        }
        """

    private static func refreshCount(_ fake: FakeTransport) -> Int {
        fake.requests.filter { $0.operationID == "authRefresh" }.count
    }

    @Test(
        "IOS-13 V6 GET /me 첫 응답 401 UNAUTHORIZED, 갱신 200, 두 번째 GET /me 200 → 결과 200, 호출 순서 GET /me, POST /auth/refresh, GET /me, 두 번째 요청은 새 액세스 토큰, 저장소에 새 리프레시 토큰"
    )
    func refreshThenRetryOnce() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .json(200, Self.meJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        let outcome = await meOutcome(service.client)

        #expect(outcome == .ok(id: "usr_01HZXK"))
        let requests = fake.requests
        #expect(requests.map(\.operationID) == ["meMe", "authRefresh", "meMe"])
        try #require(requests.count == 3)
        #expect(requests[0].header("Authorization") == "Bearer access-old-111")
        #expect(requests[2].header("Authorization") == "Bearer access-new-222")
        #expect(store.load()?.refreshToken == "refresh-new-222")
    }

    @Test(
        "IOS-13 V7 요청 5개가 동시에 401을 받으면 POST /auth/refresh 1번, 5개 모두 다시 보내 200. 대조군: 갱신 뒤 새 토큰으로 보낸 요청이 401이면 갱신을 1번 더(합 2번)"
    )
    func concurrentUnauthorizedRefreshesOnce() async throws {
        // 서버가 받아 주는 액세스 토큰. 대조군에서 바꾼다.
        let validToken = TestValue("access-new-222")
        let oldTokenArrivals = TestCounter()
        let refreshCalls = TestCounter()

        let fake = FakeTransport { request in
            switch request.operationID {
            case "authRefresh":
                let call = refreshCalls.increment()
                if call == 1 {
                    // 5개가 모두 옛 토큰으로 401을 받은 뒤 갱신이 끝나게 한다.
                    await waitUntil { oldTokenArrivals.current >= 5 }
                    try? await Task.sleep(for: .milliseconds(50))
                    return .json(200, Self.refreshJSON)
                }
                return .json(200, Self.thirdRefreshJSON)
            case "meMe":
                let auth = request.header("Authorization")
                if auth == "Bearer access-old-111" {
                    oldTokenArrivals.increment()
                }
                let valid = validToken.current
                if auth == "Bearer \(valid)" {
                    return .json(200, Self.meJSON)
                }
                return .json(401, Self.unauthorizedJSON)
            default:
                return .json(500, #"{"code":"INTERNAL","message":"테스트에 없는 호출"}"#)
            }
        }
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let client = service.client

        let outcomes = try await withThrowingTaskGroup(of: MeOutcome.self) { group in
            for _ in 0..<5 {
                group.addTask { await meOutcome(client) }
            }
            var collected: [MeOutcome] = []
            for try await outcome in group {
                collected.append(outcome)
            }
            return collected
        }

        #expect(outcomes.count == 5)
        #expect(outcomes.allSatisfy { $0 == .ok(id: "usr_01HZXK") })
        #expect(Self.refreshCount(fake) == 1)
        let meRequests = fake.requests.filter { $0.operationID == "meMe" }
        #expect(meRequests.filter { $0.header("Authorization") == "Bearer access-old-111" }.count == 5)
        #expect(meRequests.filter { $0.header("Authorization") == "Bearer access-new-222" }.count == 5)

        // 대조군: 갱신이 끝난 뒤 새 토큰도 만료됨 → 그 401로는 갱신을 1번 더 부른다
        validToken.set("access-third-333")
        let later = await meOutcome(client)

        #expect(later == .ok(id: "usr_01HZXK"))
        #expect(Self.refreshCount(fake) == 2)
        #expect(fake.requests.last?.header("Authorization") == "Bearer access-third-333")
    }

    @Test(
        "IOS-13 V18 요청 A가 옛 토큰으로 나간 뒤 요청 B의 401로 갱신이 끝나고 A의 401이 도착 → A는 갱신 없이 새 토큰으로 다시 보내 200, 갱신 합 1번"
    )
    func staleUnauthorizedRetriesWithoutRefresh() async throws {
        let oldTokenArrivals = TestCounter()
        // B가 갱신을 마치고 새 토큰으로 다시 보내면 연다. 그때까지 A의 401을 붙잡아 둔다.
        let refreshedRetrySeen = TestGate()

        let fake = FakeTransport { request in
            switch request.operationID {
            case "authRefresh":
                return .json(200, Self.refreshJSON)
            case "meMe":
                let auth = request.header("Authorization")
                if auth == "Bearer access-new-222" {
                    refreshedRetrySeen.open()
                    return .json(200, Self.meJSON)
                }
                let arrival = oldTokenArrivals.increment()
                if arrival == 1 {
                    // A: B의 갱신과 재전송이 끝난 뒤에 401을 돌려준다
                    await refreshedRetrySeen.wait()
                }
                return .json(401, Self.unauthorizedJSON)
            default:
                return .json(500, #"{"code":"INTERNAL","message":"테스트에 없는 호출"}"#)
            }
        }
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let client = service.client

        let taskA = Task { await meOutcome(client) }
        await waitUntil { oldTokenArrivals.current >= 1 }
        let taskB = Task { await meOutcome(client) }

        let outcomeB = await taskB.value
        let outcomeA = await taskA.value

        #expect(outcomeB == .ok(id: "usr_01HZXK"))
        #expect(outcomeA == .ok(id: "usr_01HZXK"))
        #expect(Self.refreshCount(fake) == 1)
        let meRequests = fake.requests.filter { $0.operationID == "meMe" }
        #expect(meRequests.filter { $0.header("Authorization") == "Bearer access-old-111" }.count == 2)
        #expect(meRequests.filter { $0.header("Authorization") == "Bearer access-new-222" }.count == 2)
    }

    @Test(
        "IOS-13 V19 Idempotency-Key: K와 본문이 있는 POST가 401 → 갱신 → 다시 보냄 → 두 번째 요청의 Idempotency-Key는 K, 본문 바이트가 같고 Authorization만 새 토큰. 대조군: 401 없이 보낸 요청도 K 그대로"
    )
    func retryKeepsIdempotencyKeyAndBody() async throws {
        // POST /books(bookAdd)에는 openapi.yaml에 Idempotency-Key 헤더가 없어,
        // 같은 헤더와 본문을 갖는 POST /sessions/{sessionId}/photos(photoRegister)로 본다.
        let key = "idem-K-0001"
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .json(200, Self.photoJSON),
            .json(200, Self.photoJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let photo = Components.Schemas.RegisterPhoto(
            blurScore: 0.12,
            byteSize: 245_760,
            contentType: "image/jpeg",
            pageNumber: 42,
            shotOrder: 1
        )

        _ = try await service.client.photoRegister(
            path: .init(sessionId: "ses_01"),
            headers: .init(Idempotency_hyphen_Key: key),
            body: .json(photo)
        )

        let requests = fake.requests
        #expect(requests.map(\.operationID) == ["photoRegister", "authRefresh", "photoRegister"])
        try #require(requests.count == 3)
        let first = requests[0]
        let retried = requests[2]
        #expect(first.header("Idempotency-Key") == key)
        #expect(first.header("Authorization") == "Bearer access-old-111")
        #expect(retried.header("Idempotency-Key") == key)
        #expect(retried.header("Authorization") == "Bearer access-new-222")
        let firstBody = try #require(first.body)
        #expect(!firstBody.isEmpty)
        #expect(retried.body == firstBody)
        #expect(retried.path == first.path)
        #expect(retried.method == first.method)

        // 대조군: 401 없이 보낸 요청도 K 그대로
        _ = try await service.client.photoRegister(
            path: .init(sessionId: "ses_01"),
            headers: .init(Idempotency_hyphen_Key: key),
            body: .json(photo)
        )

        try #require(fake.requests.count == 4)
        let direct = fake.requests[3]
        #expect(direct.operationID == "photoRegister")
        #expect(direct.header("Idempotency-Key") == key)
        #expect(direct.header("Authorization") == "Bearer access-new-222")
        #expect(Self.refreshCount(fake) == 1)
    }

    @Test("IOS-13 V8 401이 아닌 403 FORBIDDEN, 404 → 갱신 0번, 그대로 APIError.server")
    func nonUnauthorizedDoesNotRefresh() async throws {
        let fake = FakeTransport(replies: [
            .json(403, #"{"code":"FORBIDDEN","message":"권한이 없어요"}"#),
            .json(404, #"{"code":"NOT_FOUND","message":"찾을 수 없어요"}"#),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        let forbidden = await meOutcome(service.client)
        let notFound = await meOutcome(service.client)

        #expect(forbidden == .failed(.server(status: 403, code: "FORBIDDEN", message: "권한이 없어요")))
        #expect(notFound == .failed(.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")))
        #expect(Self.refreshCount(fake) == 0)
        #expect(fake.requests.map(\.operationID) == ["meMe", "meMe"])
        #expect(store.load() == Self.oldTokens)
    }

    @Test(
        "IOS-14 V11 갱신 200 뒤 다시 보낸 요청이 또 401 → 갱신을 더 부르지 않는다(합 1번), 결과는 APIError.server(status: 401, code: UNAUTHORIZED)"
    )
    func secondUnauthorizedDoesNotRefreshAgain() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .json(401, Self.unauthorizedJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        let outcome = await meOutcome(service.client)

        guard case .failed(.server(let status, let code, _)) = outcome else {
            Issue.record("다시 보낸 요청의 401이 APIError.server가 아니다: \(outcome)")
            return
        }
        #expect(status == 401)
        #expect(code == "UNAUTHORIZED")
        #expect(Self.refreshCount(fake) == 1)
        #expect(fake.requests.map(\.operationID) == ["meMe", "authRefresh", "meMe"])
    }

    @Test(
        "IOS-13 V12 갱신 요청이 연결 실패(URLError.notConnectedToInternet) → 원래 호출은 APIError.network, 리프레시 토큰은 그대로, .loggedOut 없음, 갱신 시도 1번"
    )
    func refreshNetworkFailureKeepsTokens() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        let outcome = await meOutcome(service.client)

        guard case .failed(.network) = outcome else {
            Issue.record("갱신 연결 실패가 APIError.network가 아니다: \(outcome)")
            return
        }
        #expect(store.load()?.refreshToken == "refresh-old-111")
        #expect(Self.refreshCount(fake) == 1)
        #expect(fake.requests.map(\.operationID) == ["meMe", "authRefresh"])
        let event = await firstEvent(in: service.events)
        #expect(event == nil)
    }

    @Test(
        "IOS-13 V20 V12 뒤 두 번째 GET /me가 401, 갱신 200 → 결과 200, 갱신 합 2번(V12에서 1번, 여기서 1번), 한 호출 안에서 갱신을 거듭 부르지 않는다"
    )
    func nextUnauthorizedRefreshesAgainAfterNetworkFailure() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .failure(URLError(.notConnectedToInternet)),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)

        // V12: 갱신 연결 실패
        let first = await meOutcome(service.client)
        guard case .failed(.network) = first else {
            Issue.record("갱신 연결 실패가 APIError.network가 아니다: \(first)")
            return
        }
        #expect(Self.refreshCount(fake) == 1)

        // 같은 서비스로 이어서 두 번째 GET /me
        fake.enqueue(
            .json(401, Self.unauthorizedJSON),
            .json(200, Self.refreshJSON),
            .json(200, Self.meJSON)
        )
        let second = await meOutcome(service.client)

        #expect(second == .ok(id: "usr_01HZXK"))
        #expect(Self.refreshCount(fake) == 2)
        #expect(
            fake.requests.map(\.operationID) == ["meMe", "authRefresh", "meMe", "authRefresh", "meMe"]
        )
        #expect(fake.requests.last?.header("Authorization") == "Bearer access-new-222")
        #expect(store.load()?.refreshToken == "refresh-new-222")
    }
}
