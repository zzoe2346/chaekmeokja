import DesignSystem
import SwiftUI

/// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없을 때.
/// 연결 실패면 본문이 연결 문구(`ErrorText.offline`)이고 아이콘이 `wifi.slash`다(SEO-230).
struct LaunchFailedView: View {
    let message: String
    var isOffline = false
    let onRetry: () -> Void

    var body: some View {
        LoadFailedState(
            title: String(localized: .launchFailedTitle), message: message,
            systemImage: isOffline ? "wifi.slash" : "exclamationmark.triangle", onRetry: onRetry
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
    }
}

#Preview {
    LaunchFailedView(message: ErrorText.retryLater, onRetry: {})
}
