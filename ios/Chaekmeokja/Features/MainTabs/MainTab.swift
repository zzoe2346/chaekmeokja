/// 로그인한 뒤의 탭. 순서대로 보인다.
enum MainTab: CaseIterable, Equatable, Hashable {
    case library
    case highlights
    case actions

    var title: String {
        switch self {
        case .library: String(localized: .mainTabLibrary)
        case .highlights: String(localized: .mainTabHighlights)
        case .actions: String(localized: .mainTabActions)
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
