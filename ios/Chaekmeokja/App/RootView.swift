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
            case .signIn, .agreement:
                // 약관은 로그인 화면 위 시트다(첫 진입 T1). 두 상태가 같은 갈래라 로그인 화면이 다시 그려지지 않는다.
                SignInView(appModel: appModel)
                    .sheet(isPresented: .constant(appModel.state == .agreement)) {
                        AgreementView(appModel: appModel, urlOpener: appModel.urlOpener)
                            .presentationDetents([.medium, .large])
                            // 내려 닫기는 막는다. 닫기는 "취소"(로그아웃) 하나라, 안 올라간 사진이 있으면 시트에 남아 알린다.
                            .interactiveDismissDisabled()
                    }
            case .main:
                // 계정이 바뀌면(찍기 전 시트의 Apple 로그인) 탭 화면 모델을 새 계정으로 다시 만든다.
                MainTabView()
                    .id(appModel.tabsRevision)
            }
        }
        // 돌림표는 받은 설정의 기다림이 지나야 보인다. 설정이 없으면(옛 서버, 받기 전) 곧바로 보인다.
        .environment(\.dsLoadingIndicatorDelay, appModel.config?.loadingIndicatorDelay)
    }
}
