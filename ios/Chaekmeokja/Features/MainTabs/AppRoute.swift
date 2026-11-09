/// 탭 스택에 쌓는 화면 하나. 서재·해보기·문장 탭과 복습 카드의 `NavigationStack`이 쓴다.
///
/// ④가 쓰던 `HighlightRoute(highlightId:)`는 `.highlight`와 같다.
struct AppRoute: Hashable {
    enum Screen: Hashable {
        /// 문장 상세(S13)
        case highlight
        /// 해보기 상세(S18)
        case action
        /// 책 상세(S15)
        case book
        /// 설정(S17). `id`는 비어 있다.
        case settings
        /// 계정 삭제 사유(SET-05). `id`는 비어 있다.
        case accountDelete
    }

    let screen: Screen
    let id: String

    static func highlight(_ id: String) -> AppRoute { AppRoute(screen: .highlight, id: id) }
    static func action(_ id: String) -> AppRoute { AppRoute(screen: .action, id: id) }
    static func book(_ id: String) -> AppRoute { AppRoute(screen: .book, id: id) }
    static let settings = AppRoute(screen: .settings, id: "")
    static let accountDelete = AppRoute(screen: .accountDelete, id: "")
}

/// 문장 상세로 가는 길. `AppRoute`의 옛 이름.
typealias HighlightRoute = AppRoute

extension AppRoute {
    init(highlightId: String) {
        self.init(screen: .highlight, id: highlightId)
    }

    /// `.highlight`의 문장 `id`. 다른 화면이면 그 화면의 `id`.
    var highlightId: String { id }
}
