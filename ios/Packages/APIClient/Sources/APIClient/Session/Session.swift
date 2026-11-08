/// 로그인과 로그아웃. 받은 토큰은 `TokenStore`에 둔다.
extension APIService {
    /// Apple 로그인 창이 준 identity token으로 로그인하고 받은 토큰을 저장한다.
    ///
    /// - Throws: `APIError`. 서버가 거절하면 `.server`, 저장소는 그대로다.
    public func login(appleIdentityToken: String) async throws {
        let output: Operations.authLogin.Output
        do {
            output = try await client.authLogin(
                path: .init(provider: "apple"),
                body: .json(.init(token: appleIdentityToken))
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
