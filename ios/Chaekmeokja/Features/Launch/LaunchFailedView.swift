import DesignSystem
import SwiftUI

/// 설정이나 내 정보를 받지 못했고 기기에 둔 값으로도 진행할 수 없을 때.
struct LaunchFailedView: View {
    let onRetry: () -> Void

    var body: some View {
        ContentUnavailableView {
            Label("연결하지 못했어요", systemImage: "wifi.slash")
        } description: {
            Text("잠시 뒤에 다시 해 주세요")
        } actions: {
            Button("다시 해 보기", action: onRetry)
                .dsPrimary()
        }
    }
}

#Preview {
    LaunchFailedView(onRetry: {})
}
