import APIClient
import Foundation
import Testing

@Suite
struct RefreshLoggedOutTests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let oldTokens = Tokens(accessToken: "access-old-111", refreshToken: "refresh-old-111")

    private static let unauthorizedJSON = #"{"code":"UNAUTHORIZED","message":"로그인이 필요해요"}"#
    private static let refreshInvalidJSON = #"{"code":"REFRESH_TOKEN_INVALID","message":"다시 로그인해 주세요"}"#

    private static func refreshCount(_ fake: FakeTransport) -> Int {
        fake.requests.filter { $0.operationID == "authRefresh" }.count
    }

    @Test(
        "IOS-14 V9 갱신이 401 REFRESH_TOKEN_INVALID → 저장소가 빈다. events에 .loggedOut 1번. 원래 호출은 APIError.loggedOut"
    )
    func refreshInvalidLogsOut() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(401, Self.refreshInvalidJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let recorder = EventRecorder(service.events)

        let outcome = await meOutcome(service.client)

        #expect(outcome == .failed(.loggedOut))
        #expect(store.load() == nil)
        #expect(fake.requests.map(\.operationID) == ["meMe", "authRefresh"])
        #expect(Self.refreshCount(fake) == 1)
        let events = await recorder.settled()
        #expect(events == [.loggedOut])
    }

    @Test("IOS-14 V10 동시 요청 5개가 401을 받고 갱신이 REFRESH_TOKEN_INVALID → .loggedOut은 1번만, 갱신 1번")
    func concurrentRefreshInvalidLogsOutOnce() async throws {
        let oldTokenArrivals = TestCounter()

        let fake = FakeTransport { request in
            switch request.operationID {
            case "authRefresh":
                // 5개가 모두 옛 토큰으로 401을 받은 뒤 갱신이 끝나게 한다.
                await waitUntil { oldTokenArrivals.current >= 5 }
                try? await Task.sleep(for: .milliseconds(50))
                return .json(401, Self.refreshInvalidJSON)
            case "meMe":
                if request.header("Authorization") == "Bearer access-old-111" {
                    oldTokenArrivals.increment()
                }
                return .json(401, Self.unauthorizedJSON)
            default:
                return .json(500, #"{"code":"INTERNAL","message":"테스트에 없는 호출"}"#)
            }
        }
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let recorder = EventRecorder(service.events)
        let client = service.client

        let outcomes = await withTaskGroup(of: MeOutcome.self) { group in
            for _ in 0..<5 {
                group.addTask { await meOutcome(client) }
            }
            var collected: [MeOutcome] = []
            for await outcome in group {
                collected.append(outcome)
            }
            return collected
        }

        #expect(outcomes.count == 5)
        #expect(outcomes.allSatisfy { $0 == .failed(.loggedOut) })
        #expect(Self.refreshCount(fake) == 1)
        #expect(oldTokenArrivals.current == 5)
        #expect(store.load() == nil)
        let events = await recorder.settled()
        #expect(events == [.loggedOut])
    }

    @Test(
        "IOS-14 V21 V9 뒤 이어서 GET /me → 가짜 전송 호출 0번, APIError.loggedOut, .loggedOut 이벤트는 더 오지 않는다(합 1번)"
    )
    func requestAfterLoggedOutIsNotSent() async throws {
        let fake = FakeTransport(replies: [
            .json(401, Self.unauthorizedJSON),
            .json(401, Self.refreshInvalidJSON),
        ])
        let store = InMemoryTokenStore(tokens: Self.oldTokens)
        let service = APIService(baseURL: Self.baseURL, tokenStore: store, transport: fake)
        let recorder = EventRecorder(service.events)

        // V9 상태: 갱신이 REFRESH_TOKEN_INVALID로 로그아웃됨
        let first = await meOutcome(service.client)
        #expect(first == .failed(.loggedOut))
        #expect(store.load() == nil)
        let afterV9 = await recorder.settled()
        #expect(afterV9 == [.loggedOut])
        let callsAfterV9 = fake.callCount
        #expect(callsAfterV9 == 2)

        // 같은 서비스로 이어서 GET /me
        let second = await meOutcome(service.client)

        #expect(second == .failed(.loggedOut))
        #expect(fake.callCount == callsAfterV9)
        let events = await recorder.settled()
        #expect(events == [.loggedOut])
    }
}
