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
                LaunchingView()
            case .updateRequired:
                UpdateRequiredView(onUpdate: appModel.openAppStore)
            case .launchFailed:
                LaunchFailedView(onRetry: { Task { await appModel.start() } })
            case .signIn:
                SignInView(appModel: appModel)
            case .agreement:
                AgreementView(appModel: appModel, urlOpener: appModel.urlOpener)
            case .main:
                MainTabView()
            }
        }
    }
}
