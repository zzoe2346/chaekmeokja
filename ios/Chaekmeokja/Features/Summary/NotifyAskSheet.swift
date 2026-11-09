import DesignSystem
import SwiftUI

/// 알림 시간 묻기(`v2-SummaryNotify`, ACT-06). 처음 문장을 남긴 세션의 S11에서 한 번.
struct NotifyAskSheet: View {
    let model: SummaryModel

    var body: some View {
        ScrollView {
            VStack(spacing: DSSpacing.s4) {
                VStack(spacing: DSSpacing.s3) {
                    Image(systemName: "bell")
                        .font(.title)
                        .foregroundStyle(DSColor.brand)
                        .frame(width: 56, height: 56)
                        .background(DSColor.brandTint, in: RoundedRectangle(cornerRadius: DSRadius.lg))
                        .accessibilityHidden(true)
                    Text("다시 꺼내 드릴까요?")
                        .font(.title2.bold())
                    Text("남긴 문장 하나를 하루에 한 번, 정한 시간에 알림으로 보내 드려요")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 0) {
                    Button {
                        model.toggleNotifyWheel()
                    } label: {
                        HStack {
                            Text("알림 시간").foregroundStyle(DSColor.ink)
                            Spacer()
                            Text(model.notifyTimeText).monospacedDigit()
                        }
                        .frame(minHeight: 52)
                    }
                    .padding(.horizontal, DSSpacing.s4)
                    if model.isNotifyWheelOpen {
                        ReviewTimeWheel(
                            time: Binding(get: { model.notifyTime }, set: { model.pickNotifyTime($0) }),
                            minuteOptions: model.notifyMinuteOptions
                        )
                    }
                }
                .background(DSColor.bg, in: RoundedRectangle(cornerRadius: DSRadius.md))
                Text(model.notifyStepText)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
                    .multilineTextAlignment(.center)
                if let error = model.notifyError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(DSColor.warning)
                }
                VStack(spacing: DSSpacing.s1) {
                    Button("좋아요") { Task { await model.acceptNotify() } }
                        .dsPrimary()
                    Button("나중에") { Task { await model.declineNotify() } }
                        .buttonStyle(.plain)
                        .frame(minHeight: 48)
                }
                .disabled(model.isNotifySaving)
            }
            .padding(DSSpacing.s4)
        }
        .presentationDetents([.medium, .large])
        .interactiveDismissDisabled(model.isNotifySaving)
    }
}
