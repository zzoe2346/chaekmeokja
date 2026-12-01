import DesignSystem
import SwiftUI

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
                LaunchFailedView(
                    message: appModel.launchFailedMessage, isOffline: appModel.isLaunchFailedOffline,
                    onRetry: { Task { await appModel.start() } })
            case .signIn:
                SignInView(appModel: appModel)
            case .agreement:
                AgreementView(appModel: appModel, urlOpener: appModel.urlOpener)
            case .main:
                MainTabView()
            }
        }
        // 돌림표는 받은 설정의 기다림이 지나야 보인다. 설정이 없으면(옛 서버, 받기 전) 곧바로 보인다(SEO-212).
        .environment(\.dsLoadingIndicatorDelay, appModel.config?.loadingIndicatorDelay)
    }
}
