import SwiftUI

#if DEBUG
    import DesignSystem
#endif

/// 앱 루트. `AppModel.state`에 따라 화면을 고른다.
struct RootView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        Group {
            switch appModel.state {
            case .launching:
                ProgressView()
            case .updateRequired:
                UpdateRequiredView(onUpdate: appModel.openAppStore)
            case .launchFailed:
                LaunchFailedView(onRetry: { Task { await appModel.start() } })
            case .signIn, .agreement:
                // 단위 2·3이 로그인과 약관 화면으로 바꾼다.
                ProgressView()
            case .main:
                MainTabView()
            }
        }
    }

    /// 서재 탭 자리. 단위 4가 서재 화면으로 바꾼다.
    struct LibraryPlaceholder: View {
        @State private var model = RootModel()

        var body: some View {
            NavigationStack {
                Color.clear
                    .navigationTitle(model.title)
                    #if DEBUG
                        .toolbar {
                            ToolbarItem(placement: .topBarTrailing) {
                                NavigationLink("컴포넌트 보기") {
                                    ComponentGallery()
                                }
                            }
                        }
                    #endif
            }
        }
    }
}
