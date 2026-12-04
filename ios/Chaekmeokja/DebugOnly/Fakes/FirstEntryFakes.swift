import APIClient
import Foundation

/// 첫 진입 흐름(`-screen signIn -state firstEntry`)의 가짜. 로그인과 약관 확인이 늘 된다.

/// Apple 창을 띄우지 않고 곧바로 인증 값을 준다.
struct ScreenAppleAuthorizer: AppleAuthorizing {
    func authorize(nonceHash: String) async throws -> AppleAuthorization {
        AppleAuthorization(identityToken: "fake-identity-token", authorizationCode: "fake-authorization-code")
    }
}

/// 로그인·개발용 로그인·로그아웃이 모두 된다. 실제 클라이언트처럼 로그인하면 토큰을 남기고 로그아웃하면 지운다.
/// 토큰이 없으면 시작 분기가 로그인 화면으로 되돌린다.
struct ScreenAuthAPI: AuthAPI {
    let tokenStore: InMemoryTokenStore

    func login(apple credential: AppleCredential) async throws {
        tokenStore.save(Tokens(accessToken: "fake-access", refreshToken: "fake-refresh"))
    }

    func login(dev name: String) async throws {
        tokenStore.save(Tokens(accessToken: "fake-access", refreshToken: "fake-refresh"))
    }

    func logout() async {
        tokenStore.clear()
    }
}

/// 약관 확인이 된다.
struct ScreenAgreementAPI: AgreementAPI {
    func confirmAgreements(_ agreements: Agreements) async throws {}
}
