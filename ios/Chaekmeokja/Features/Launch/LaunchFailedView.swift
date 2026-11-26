import DesignSystem
import SwiftUI

/// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없을 때.
struct LaunchFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        LoadFailedState(title: String(localized: .launchFailedTitle), systemImage: "wifi.slash", onRetry: onRetry)
    }
}

#Preview {
    LaunchFailedView(onRetry: {})
}
