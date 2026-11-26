import DesignSystem
import SwiftUI

/// 앱을 열고 설정과 내 정보를 확인하는 동안(`.launching`).
///
/// 시작 화면(Info.plist의 시작 화면 설정)과 같은 바탕과 그림을 같은 자리에 이어서 보인다.
/// 스피너는 그림 아래에 겹쳐 놓아 그림을 밀어 올리지 않는다(IOS-29).
struct LaunchingView: View {
    var body: some View {
        // 바탕은 시작 화면 설정과 같은 에셋 "LaunchBackground"(DSColor.launchBackground)
        DSColor.launchBackground
            .ignoresSafeArea()
            .overlay {
                Image("LaunchLogo")
                    .overlay(alignment: .bottom) {
                        ProgressView()
                            .offset(y: 48)
                    }
                    .accessibilityHidden(true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(localized: .launchChecking))
    }
}

#Preview {
    LaunchingView()
}
