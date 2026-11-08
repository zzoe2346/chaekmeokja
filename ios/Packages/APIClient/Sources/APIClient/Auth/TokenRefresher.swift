import Foundation
import OpenAPIRuntime

/// 액세스 토큰 갱신을 한 번에 하나만 한다.
///
/// 동시에 401을 받은 요청은 진행 중인 갱신 하나를 기다린다. 리프레시 토큰을 두 번 쓰면
/// 서버가 탈취로 보고 모든 기기를 로그아웃시킨다(AUTH-02).
actor TokenRefresher {
    enum Outcome: Sendable {
        /// 이 토큰으로 다시 보낸다.
        case refreshed(Tokens)
        /// 갱신하지 못했다. 원래 호출은 이 에러로 끝난다.
        case failed(APIError)
    }

    private let tokenStore: any TokenStore
    /// 인증 미들웨어 없이 `/auth/refresh`를 부르는 클라이언트.
    private let refreshClient: Client
    /// 갱신이 거절돼 저장소를 비웠을 때 한 번 부른다.
    private let onLoggedOut: @Sendable () -> Void
    private var inFlight: Task<Outcome, Never>?

    init(tokenStore: any TokenStore, refreshClient: Client, onLoggedOut: @escaping @Sendable () -> Void) {
        self.tokenStore = tokenStore
        self.refreshClient = refreshClient
        self.onLoggedOut = onLoggedOut
    }

    /// `rejectedAccessToken`으로 보낸 요청이 401을 받았을 때 부른다.
    func tokens(replacing rejectedAccessToken: String) async -> Outcome {
        if let inFlight {
            return await inFlight.value
        }
        guard let current = tokenStore.load() else {
            return .failed(.loggedOut)
        }
        if current.accessToken != rejectedAccessToken {
            // 그 사이 다른 요청이 이미 갱신했다. 지금 토큰으로 다시 보낸다.
            return .refreshed(current)
        }
        // 갱신이 끝나는 순간 같은 actor 안에서 inFlight를 비운다. 그 뒤에 온 401은 새 결과를 기다리지 않고 위의 토큰 비교로 간다.
        let task = Task {
            let outcome = await refresh(using: current.refreshToken)
            inFlight = nil
            return outcome
        }
        inFlight = task
        return await task.value
    }

    private func refresh(using refreshToken: String) async -> Outcome {
        do {
            let output = try await refreshClient.authRefresh(body: .json(.init(refreshToken: refreshToken)))
            switch output {
            case .ok(let ok):
                let body = try ok.body.json
                let tokens = Tokens(accessToken: body.accessToken, refreshToken: body.refreshToken)
                tokenStore.save(tokens)
                return .refreshed(tokens)
            case .default(let statusCode, let response):
                let body = try response.body.json
                if statusCode == 401 && body.code == "REFRESH_TOKEN_INVALID" {
                    // 갱신 하나만 여기에 오므로 동시에 401을 받은 요청이 여럿이어도 알림은 한 번이다.
                    tokenStore.clear()
                    onLoggedOut()
                    return .failed(.loggedOut)
                }
                return .failed(APIError.from(statusCode: statusCode, body: body))
            }
        } catch {
            // 연결 실패: 토큰은 그대로 두고 거듭 시도하지 않는다(spec Decisions).
            return .failed(APIError.from(error))
        }
    }
}
