import DesignSystem
import SwiftUI

/// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없을 때.
struct LaunchFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label(String(localized: .launchFailedTitle), systemImage: "wifi.slash")
        } description: {
            Text(.launchFailedMessage)
        } actions: {
            Button(String(localized: .launchFailedRetry), action: onRetry)
                .dsPrimary()
        }
    }
}

#Preview {
    LaunchFailedView(onRetry: {})
}
