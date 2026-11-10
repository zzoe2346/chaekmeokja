import SwiftUI

/// 탭 스택의 목적지. 스택마다 `.navigationDestination(for: AppRoute.self)`에서 쓴다.
struct AppRouteDestination: View {
    let route: AppRoute
    @Environment(\.openHighlight) private var openRoute

    var body: some View {
        switch route.screen {
        case .highlight:
            HighlightDetailView(id: route.id, onSelectAction: { openRoute(.action($0)) })
        case .action:
            ActionDetailView(id: route.id)
        case .book:
            BookDetailView(id: route.id)
        case .settings:
            SettingsView()
        case .accountDelete:
            DeleteReasonView()
        }
    }
}

extension View {
    /// 스택 안 맨 아래 화면에 붙인다. 쌓인 `AppRoute`를 화면으로 바꾼다.
    func appRouteDestinations() -> some View {
        navigationDestination(for: AppRoute.self) { AppRouteDestination(route: $0) }
    }

    /// `NavigationStack` 바깥에 붙인다. 쌓인 화면들이 `openHighlight`로 경로에 더하고,
    /// S18의 삭제 뒤에는 `onActionDeleted`를 부른다. 없으면 상세만 닫는다(실행 취소 띠는 해보기 목록만 띄운다).
    /// S15에서 책을 바꾸면 `onBookChanged`를 부르고, 지우면 그 S15부터 위를 모두 닫는다.
    func appRouteEnvironment(
        path: Binding<[AppRoute]>,
        onActionDeleted: (@MainActor (String) -> Void)? = nil,
        onBookChanged: @escaping @MainActor () -> Void = {}
    ) -> some View {
        self
            .environment(\.openHighlight) { path.wrappedValue.append($0) }
            .environment(\.bookChanged, onBookChanged)
            .environment(\.bookDeleted) { id in
                if let index = path.wrappedValue.firstIndex(of: .book(id)) {
                    path.wrappedValue.removeSubrange(index...)
                }
            }
            .environment(\.actionDeleted) { id in
                if let onActionDeleted {
                    onActionDeleted(id)
                } else if path.wrappedValue.last == .action(id) {
                    path.wrappedValue.removeLast()
                }
            }
    }
}
