import DesignSystem
import SwiftUI

/// S19 업데이트 필요(`v2-UpdateRequired`).
struct UpdateRequiredView: View {
    let onUpdate: () -> Void

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            Spacer()
            Image(systemName: "arrow.down.to.line")
                .font(.system(size: 34, weight: .semibold))
                .foregroundStyle(DSColor.brand)
                .frame(width: 72, height: 72)
                .background(DSColor.brandTint, in: .rect(cornerRadius: 20))
                .accessibilityHidden(true)
            Text("업데이트가 필요해요")
                .font(.title2.bold())
            Text("이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요.")
                .font(.body)
                .foregroundStyle(DSColor.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
            Button("앱 스토어에서 업데이트", action: onUpdate)
                .dsPrimary()
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s6)
    }
}

#Preview {
    UpdateRequiredView(onUpdate: {})
}
