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
    /// 개발용 로그인(`POST /auth/dev/login`). 서버가 `AUTH_DEV_LOGIN=true`일 때만 있다. 앱은 Debug 빌드에서만 부른다.
    ///
    /// - Parameter name: 영문 소문자, 숫자, `-`, 1~40자. 같은 이름이면 같은 계정이다.
    /// - Throws: `APIError`. 서버에서 꺼져 있으면 404.
    func login(dev name: String) async throws
    /// 게스트로 시작(`POST /auth/guest`). 새 계정을 만들고 받은 토큰을 저장한다.
    func loginAsGuest() async throws
    /// 게스트 계정에 Apple을 붙인다(`POST /auth/apple/link`). 받은 토큰을 저장한다.
    ///
    /// 그 Apple 계정이 이미 있으면 서버는 그 계정으로 로그인한 토큰을 준다. 그때는 새 토큰을 저장하기 전에
    /// 지금(게스트) 토큰으로 게스트 계정을 지운다(`DELETE /me`). 지우기가 실패해도 로그인은 이어 간다.
    /// - Parameter guestUserID: 지금 게스트의 사용자 ID. 응답의 사용자 ID와 다르면 다른 계정으로 바뀐 것이다.
    /// - Returns: 이미 있던 Apple 계정으로 바뀌었으면 true(게스트 데이터는 따라오지 않는다).
    /// - Throws: `APIError`. 저장소는 그대로다.
    func link(apple credential: AppleCredential, guestUserID: String) async throws -> Bool
    func logout() async
}

extension AuthAPI {
    /// 게스트 시작을 쓰지 않는 구현(테스트 가짜 등)의 기본값.
    public func loginAsGuest() async throws {
        throw APIError.unexpected(status: 404)
    }

    /// 게스트 붙이기를 쓰지 않는 구현(테스트 가짜 등)의 기본값.
    public func link(apple credential: AppleCredential, guestUserID: String) async throws -> Bool {
        throw APIError.unexpected(status: 404)
    }

    /// 개발용 로그인을 쓰지 않는 구현(테스트 가짜 등)의 기본값.
    public func login(dev name: String) async throws {
        throw APIError.unexpected(status: 404)
    }
}

/// 로그인과 로그아웃. 받은 토큰은 `TokenStore`에 둔다.
extension APIService: AuthAPI {
    /// Apple 로그인 창이 준 값으로 로그인하고 받은 토큰을 저장한다.
    ///
    /// - Throws: `APIError`. 서버가 거절하면 `.server`, 저장소는 그대로다.
    public func login(apple credential: AppleCredential) async throws {
        try await login(
            provider: "apple",
            body: .init(
                authorizationCode: credential.authorizationCode,
                nonce: credential.nonce,
                token: credential.identityToken
            )
        )
    }

    public func login(dev name: String) async throws {
        try await login(provider: "dev", body: .init(token: name))
    }

    public func loginAsGuest() async throws {
        let output: Operations.authGuest.Output
        do {
            output = try await client.authGuest()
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

    public func link(apple credential: AppleCredential, guestUserID: String) async throws -> Bool {
        let output: Operations.authLink.Output
        do {
            output = try await client.authLink(
                path: .init(provider: "apple"),
                body: .json(
                    .init(
                        authorizationCode: credential.authorizationCode,
                        nonce: credential.nonce,
                        token: credential.identityToken
                    )))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else {
                throw APIError.unexpected(status: 200)
            }
            let switched = body.user.id != guestUserID
            if switched {
                // 이미 있던 Apple 계정으로 바뀌었다. 남은 게스트 계정(예시 책뿐)을 지금 토큰으로 지운다.
                try? await deleteAccount(reason: nil)
            }
            tokenStore.save(Tokens(accessToken: body.accessToken, refreshToken: body.refreshToken))
            return switched
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else {
                throw APIError.unexpected(status: statusCode)
            }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }

    private func login(provider: String, body: Components.Schemas.LoginRequest) async throws {
        let output: Operations.authLogin.Output
        do {
            output = try await client.authLogin(path: .init(provider: provider), body: .json(body))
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
