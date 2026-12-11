import DesignSystem
import SwiftUI

/// 앱을 열고 설정과 내 정보를 확인하는 동안(`.launching`).
///
/// 시작 화면(Info.plist의 시작 화면 설정)과 같은 바탕과 초록 점을 같은 자리에 이어서 보인다.
/// 돌림표 대신 그 점이 숨 쉬듯 커졌다 줄어든다.
struct LaunchingView: View {
    var body: some View {
        DSColor.launchBackground  // 시작 화면 설정과 같은 에셋 "LaunchBackground"
            .ignoresSafeArea()
            .overlay {
                Image("LaunchLogo")
                    .dsBreathing()
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: .launchChecking))
    }
}

#Preview {
    LaunchingView()
}
