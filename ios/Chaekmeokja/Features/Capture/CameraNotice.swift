import DesignSystem
import SwiftUI

/// 촬영(S06)에서 미리 보기 대신 뜨는 안내. 권한 거절(`v2-CameraDenied`)과 카메라를 켤 수 없음(CAP-01)이 같은 틀을 쓴다.
/// 검은 바탕이라 다크 환경으로 그린다. 라이트에서 주요 버튼(`.primary` 틴트)이 검은 바탕에 묻히지 않게.
struct CameraNotice: View {
    let title: String
    let actionTitle: String
    let action: () -> Void
    let close: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            // 카메라 기호는 큰 제목 역할의 크기에 굵기만 보통으로.
            Image(systemName: "camera.fill")
                .dsTextStyle(.brandTitle)
                .fontWeight(.regular)
                .foregroundStyle(DSColor.onCamera)
            Text(title)
                .dsTextStyle(.itemTitle)
                .foregroundStyle(DSColor.onCamera)
            Button(actionTitle, action: action)
                .dsPrimary()
            Button(String(localized: .captureClose), action: close)
                .dsSecondary()
        }
        .padding(DSSpacing.s4)
        .environment(\.colorScheme, .dark)
    }
}
