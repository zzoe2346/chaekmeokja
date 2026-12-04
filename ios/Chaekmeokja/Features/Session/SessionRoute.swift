import APIClient

/// 세션 화면 안에서 지금 그리는 것. 모두 `sessionId`를 갖는다.
enum SessionRoute: Hashable, Sendable {
    /// 독서 중(S05).
    case reading(sessionId: String)
    /// 되짚어 보기(S08).
    case review(sessionId: String)
    /// 해보기 제안(S10).
    case action(sessionId: String)
    /// 완료 요약(S11).
    case summary(sessionId: String)

    var sessionId: String {
        switch self {
        case .reading(let id), .review(let id), .action(let id), .summary(let id): id
        }
    }

    /// 마치기 뒤 갈 곳. 울림은 되짚어 보기에서 고르므로 따로 들르지 않는다.
    static func after(_ next: ReviewNext, sessionId: String) -> SessionRoute {
        next == .action ? .action(sessionId: sessionId) : .summary(sessionId: sessionId)
    }
}

extension SessionRoute: Identifiable {
    /// 세션 화면은 세션마다 하나다. 안에서 경로가 바뀌어도 화면을 새로 띄우지 않는다.
    var id: String { sessionId }
}
