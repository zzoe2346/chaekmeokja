/// 세션 화면 안에서 지금 그리는 것. 모두 `sessionId`를 갖는다.
enum SessionRoute: Hashable, Sendable {
    /// 독서 중(S05).
    case reading(sessionId: String)
    /// 되짚어 보기(S08).
    case review(sessionId: String)
    /// 해보기 제안 자리(S10, ③이 채운다).
    case action(sessionId: String)
    /// 완료 요약 자리(S11, ③이 채운다).
    case summary(sessionId: String)

    var sessionId: String {
        switch self {
        case .reading(let id), .review(let id), .action(let id), .summary(let id): id
        }
    }
}

extension SessionRoute: Identifiable {
    /// 세션 화면은 세션마다 하나다. 안에서 경로가 바뀌어도 화면을 새로 띄우지 않는다.
    var id: String { sessionId }
}
