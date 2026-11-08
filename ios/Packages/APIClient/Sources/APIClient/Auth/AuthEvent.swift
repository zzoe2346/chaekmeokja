/// 화면 밖에서 일어난 인증 변화. 토큰을 담지 않는다.
public enum AuthEvent: Sendable, Equatable {
    /// 저장한 토큰을 지웠다. 로그인 화면을 보여 준다.
    case loggedOut
}
