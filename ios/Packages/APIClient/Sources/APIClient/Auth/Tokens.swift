/// 서버가 준 액세스 토큰과 리프레시 토큰.
///
/// 설명 문자열에 토큰 값을 넣지 않는다(루트 CLAUDE.md "로그와 이벤트").
public struct Tokens: Sendable, Equatable, CustomStringConvertible {
    public var accessToken: String
    public var refreshToken: String

    public init(accessToken: String, refreshToken: String) {
        self.accessToken = accessToken
        self.refreshToken = refreshToken
    }

    public var description: String { "Tokens(<가림>)" }
}
