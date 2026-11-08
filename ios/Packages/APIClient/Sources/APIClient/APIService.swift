import Foundation
import OpenAPIRuntime

/// 화면 모델이 서버를 부르는 입구. 인증 헤더, 토큰 갱신, 로그아웃 알림을 여기서 다룬다.
public final class APIService: Sendable {
    /// 생성된 클라이언트. 인증 미들웨어가 붙어 있다.
    public let client: Client
    /// 로그아웃 같은 인증 변화.
    public let events: AsyncStream<AuthEvent>

    private let tokenStore: any TokenStore
    private let eventContinuation: AsyncStream<AuthEvent>.Continuation

    public init(baseURL: URL, tokenStore: any TokenStore, transport: any ClientTransport) {
        let (events, continuation) = AsyncStream.makeStream(of: AuthEvent.self)
        self.events = events
        self.eventContinuation = continuation
        self.tokenStore = tokenStore
        let refresher = TokenRefresher(
            tokenStore: tokenStore,
            refreshClient: Client(serverURL: baseURL, transport: transport),
            onLoggedOut: { continuation.yield(.loggedOut) }
        )
        self.client = Client(
            serverURL: baseURL,
            transport: transport,
            middlewares: [AuthMiddleware(tokenStore: tokenStore, refresher: refresher)]
        )
    }
}
