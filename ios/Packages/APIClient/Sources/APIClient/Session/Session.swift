/// Apple 로그인 창이 준 값과 그 시도의 원래 nonce. 서버 본문 `{ token, authorizationCode, nonce }`.
public struct AppleCredential: Sendable {
    public let identityToken: String
    public let authorizationCode: String
    /// Apple 요청에 해시로 넣은 원래 값.
    public let nonce: String

    public init(identityToken: String, authorizationCode: String, nonce: String) {
        self.identityToken = identityToken
        self.authorizationCode = authorizationCode
        self.nonce = nonce
    }
}

extension AppleCredential: CustomStringConvertible {
    /// 토큰과 nonce를 담지 않는다.
    public var description: String { "AppleCredential(…)" }
}

/// 로그인과 로그아웃. 앱 루트만 부른다.
public protocol AuthAPI: Sendable {
    /// - Throws: `APIError`
    func login(apple credential: AppleCredential) async throws
    func logout() async
}

/// 로그인과 로그아웃. 받은 토큰은 `TokenStore`에 둔다.
extension APIService: AuthAPI {
    /// Apple 로그인 창이 준 값으로 로그인하고 받은 토큰을 저장한다.
    ///
    /// - Throws: `APIError`. 서버가 거절하면 `.server`, 저장소는 그대로다.
    public func login(apple credential: AppleCredential) async throws {
        let output: Operations.authLogin.Output
        do {
            output = try await client.authLogin(
                path: .init(provider: "apple"),
                body: .json(
                    .init(
                        authorizationCode: credential.authorizationCode,
                        nonce: credential.nonce,
                        token: credential.identityToken
                    ))
            )
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else {
                throw APIError.unexpected(status: 200)
            }
            tokenStore.save(Tokens(accessToken: body.accessToken, refreshToken: body.refreshToken))
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else {
                throw APIError.unexpected(status: statusCode)
            }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }

    /// 서버에 로그아웃을 알리고 저장한 토큰을 지운다.
    ///
    /// 서버 응답(204, 401, 5xx, 연결 실패)과 상관없이 저장소를 비우고 끝난다. 저장한 토큰이 없으면 서버를 부르지 않는다.
    public func logout() async {
        guard let tokens = tokenStore.load() else {
            return
        }
        _ = try? await client.authLogout(body: .json(.init(refreshToken: tokens.refreshToken)))
        tokenStore.clear()
    }
}
