import DesignSystem
import SwiftUI

/// S19 업데이트 필요(`v2-UpdateRequired`).
struct UpdateRequiredView: View {
    let onUpdate: () -> Void
    /// 아이콘 판과 심볼 크기. 글자 크기 설정을 따른다.
    @ScaledMetric(relativeTo: .largeTitle) private var symbolSize: CGFloat = 34
    @ScaledMetric(relativeTo: .largeTitle) private var tileSize: CGFloat = 72

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            Spacer()
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: symbolSize, weight: .semibold))
                .foregroundStyle(DSColor.brand)
                .frame(width: tileSize, height: tileSize)
                .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
                .accessibilityHidden(true)
            Text(.launchUpdateTitle)
                .font(.title2.bold())
            Text("이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요")
                .font(.body)
                .foregroundStyle(DSColor.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button(String(localized: .launchUpdateButton), action: onUpdate)
                .dsPrimary()
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
    }
}

#Preview {
    UpdateRequiredView(onUpdate: {})
}
