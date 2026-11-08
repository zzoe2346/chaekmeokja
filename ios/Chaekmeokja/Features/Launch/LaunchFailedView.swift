import DesignSystem
import SwiftUI

/// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없을 때.
struct LaunchFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("인터넷에 연결되어 있지 않아요", systemImage: "wifi.slash")
        } description: {
            Text("연결을 확인하고 다시 해 주세요")
        } actions: {
            Button("다시 해 보기", action: onRetry)
                .dsPrimary()
        }
    }
}

#Preview {
    LaunchFailedView(onRetry: {})
}
