import DesignSystem
import SwiftUI

/// S19 업데이트 필요(`v2-UpdateRequired`).
struct UpdateRequiredView: View {
    let onUpdate: () -> Void
    /// 아이콘 판 크기. 글자 크기 설정을 따른다.
    @ScaledMetric(relativeTo: .largeTitle) private var tileSize: CGFloat = DSSize.heroIcon

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            Spacer()
            DSIconTile(size: tileSize) {
                // 심볼은 큰 제목 글자 크기(34)를 따라 판과 함께 커진다.
                Image(systemName: "arrow.down.to.line")
                    .dsTextStyle(.brandTitle)
                    .fontWeight(.semibold)
            }
            Text(.launchUpdateTitle)
                .dsTextStyle(.screenTitle)
            Text(.launchUpdateMessage)
                .foregroundStyle(DSColor.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button(String(localized: .launchUpdateButton), action: onUpdate)
                .dsPrimary()
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
    }
}

#Preview {
    UpdateRequiredView(onUpdate: {})
}
