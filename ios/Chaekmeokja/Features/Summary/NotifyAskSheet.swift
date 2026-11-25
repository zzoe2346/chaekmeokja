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
                        .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
                        .accessibilityHidden(true)
                    Text(.summaryNotifyTitle)
                        .font(.title2.bold())
                    Text(.summaryNotifyBody)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 0) {
                    Button {
                        model.toggleNotifyWheel()
                    } label: {
                        HStack {
                            Text(.summaryNotifyTime).foregroundStyle(DSColor.ink)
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
                .background(DSColor.bg, in: .rect(cornerRadius: DSRadius.md))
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
                    Button(String(localized: .summaryNotifyAccept)) { Task { await model.acceptNotify() } }
                        .dsPrimary()
                    Button(String(localized: .summaryNotifyDecline)) { Task { await model.declineNotify() } }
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
