import DesignSystem
import SwiftUI

/// 독서 세션 화면(전체 화면, 탭 숨김). `SessionRoute`에 따라 그린다.
struct SessionFlowView: View {
    @Environment(AppModel.self) private var appModel
    let route: SessionRoute

    var body: some View {
        switch route {
        case .reading, .review, .action, .summary:
            SessionPlaceholderView(onClose: { appModel.dismissSession() })
        }
    }
}

/// 아직 채우지 않은 자리. "서재로 돌아가기" 하나.
struct SessionPlaceholderView: View {
    let onClose: () -> Void

    var body: some View {
        VStack {
            Spacer()
            Button("서재로 돌아가기", action: onClose)
                .dsPrimary()
            Spacer()
        }
        .padding(DSSpacing.s4)
    }
}
