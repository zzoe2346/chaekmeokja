import APIClient

/// 세션 화면 안에서 지금 그리는 것. 모두 `sessionId`를 갖는다.
enum SessionRoute: Hashable, Sendable {
    /// 독서 중(S05).
    case reading(sessionId: String)
    /// 되짚어 보기(S08).
    case review(sessionId: String)
    /// 울림 장(SEO-275). 되짚어 보기를 마친 뒤 방금 확정한 문장(`highlightIds`, 읽은 순서)마다 한 장.
    /// 끝나거나 건너뛰면 `next`로 간다.
    case feeling(sessionId: String, highlightIds: [String], next: ReviewNext)
    /// 해보기 제안(S10).
    case action(sessionId: String)
    /// 완료 요약(S11).
    case summary(sessionId: String)

    var sessionId: String {
        switch self {
        case .reading(let id), .review(let id), .action(let id), .summary(let id): id
        case .feeling(let id, _, _): id
        }
    }

    /// 마치기 뒤 갈 곳. 울림 장이 끝난 뒤에도 같다.
    static func after(_ next: ReviewNext, sessionId: String) -> SessionRoute {
        next == .action ? .action(sessionId: sessionId) : .summary(sessionId: sessionId)
    }
}

extension SessionRoute: Identifiable {
    /// 세션 화면은 세션마다 하나다. 안에서 경로가 바뀌어도 화면을 새로 띄우지 않는다.
    var id: String { sessionId }
}
