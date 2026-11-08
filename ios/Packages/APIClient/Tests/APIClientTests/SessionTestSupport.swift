import APIClient
import Foundation

/// 로그인·로그아웃 테스트가 쓰는 도우미.

/// `login(apple:)`을 identity token과 고정 authorizationCode·nonce로 부르고 던진 에러를 `APIError`로 돌려준다. 성공하면 nil.
func loginError(_ service: APIService, appleIdentityToken: String) async -> APIError? {
    do {
        try await service.login(
            apple: AppleCredential(
                identityToken: appleIdentityToken,
                authorizationCode: "apple-auth-code-session",
                nonce: "raw-nonce-session"
            )
        )
        return nil
    } catch {
        return APIError.from(error)
    }
}

/// 요청 본문 JSON 객체에서 문자열 칸 하나. 본문이 없거나 JSON 객체가 아니거나 칸이 없으면 nil.
func jsonString(_ body: Data?, _ key: String) -> String? {
    guard let body,
        let object = try? JSONSerialization.jsonObject(with: body) as? [String: Any]
    else {
        return nil
    }
    return object[key] as? String
}
