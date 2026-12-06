/// 로그인한 뒤의 탭. 순서대로 보인다. 앱을 열면 홈이 먼저 보인다.
enum MainTab: CaseIterable, Equatable, Hashable {
    /// 오늘 할 것. 읽고 있는 책 히어로, 이어서 하기, 오늘의 문장, 최근 문장(`LibraryView`).
    case home
    /// 책을 보는 곳. 표지 책장(`ShelfView`).
    case library
    case highlights
    case actions
    /// 한 달 동안 읽은 날, 읽은 시간, 남긴 문장(`StatsView`).
    case stats

    var title: String {
        switch self {
        case .home: String(localized: .mainTabHome)
        case .library: String(localized: .mainTabLibrary)
        case .highlights: String(localized: .mainTabHighlights)
        case .actions: String(localized: .mainTabActions)
        case .stats: String(localized: .mainTabStats)
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .library: "books.vertical"
        case .highlights: "quote.opening"
        case .actions: "checklist"
        case .stats: "chart.bar.xaxis"
        }
    }
}
