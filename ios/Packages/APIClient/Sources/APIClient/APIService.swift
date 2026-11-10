import Foundation
import OpenAPIRuntime
import OpenAPIURLSession

/// 화면 모델이 서버를 부르는 입구. 인증 헤더, 토큰 갱신, 로그아웃 알림을 여기서 다룬다.
public final class APIService: Sendable {
    /// 생성된 클라이언트. 인증 미들웨어가 붙어 있다.
    public let client: Client
    /// 로그아웃 같은 인증 변화.
    public let events: AsyncStream<AuthEvent>

    let tokenStore: any TokenStore
    let baseURL: URL
    let transport: any ClientTransport
    let authMiddleware: AuthMiddleware
    private let eventContinuation: AsyncStream<AuthEvent>.Continuation

    public init(baseURL: URL, tokenStore: any TokenStore, transport: any ClientTransport) {
        let (events, continuation) = AsyncStream.makeStream(of: AuthEvent.self)
        self.events = events
        self.eventContinuation = continuation
        self.tokenStore = tokenStore
        self.baseURL = baseURL
        self.transport = transport
        let refresher = TokenRefresher(
            tokenStore: tokenStore,
            refreshClient: Client(serverURL: baseURL, configuration: .server, transport: transport),
            onLoggedOut: { continuation.yield(.loggedOut) }
        )
        let authMiddleware = AuthMiddleware(tokenStore: tokenStore, refresher: refresher)
        self.authMiddleware = authMiddleware
        self.client = Client(
            serverURL: baseURL, configuration: .server, transport: transport, middlewares: [authMiddleware])
    }

    /// 앱이 쓰는 서비스. `URLSession`으로 보낸다.
    public static func live(baseURL: URL, tokenStore: any TokenStore) -> APIService {
        APIService(baseURL: baseURL, tokenStore: tokenStore, transport: URLSessionTransport())
    }
}
