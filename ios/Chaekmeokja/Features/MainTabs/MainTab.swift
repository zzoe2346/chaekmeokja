/// 로그인한 뒤의 탭. 순서대로 보인다.
enum MainTab: CaseIterable, Equatable, Hashable {
    case library
    case highlights
    case actions

    var title: String {
        switch self {
        case .library: "서재"
        case .highlights: "문장"
        case .actions: "해보기"
        }
    }

    var systemImage: String {
        switch self {
        case .library: "books.vertical"
        case .highlights: "quote.opening"
        case .actions: "checklist"
        }
    }
}
