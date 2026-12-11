import DesignSystem
import SwiftUI

/// 알림 시간 묻기(`v2-SummaryNotify`, ACT-06). 처음 문장을 남긴 세션의 S11에서 한 번.
/// 틀은 묻는 시트(`DSPromptSheet`): 가운데 본문(`NotifyAskBody`), 아래 바(`NotifyAskBar`)에 좋아요와 나중에.
struct NotifyAskSheet: View {
    let model: SummaryModel

    var body: some View {
        DSPromptSheet(
            content: { NotifyAskBody(model: model) },
            bar: { NotifyAskBar(model: model) }
        )
        // .medium은 단위 안내 줄이 처음부터 잘린다. 본문 전체가 보이는 높이로 연다.
        .presentationDetents([.fraction(0.7), .large])
        .interactiveDismissDisabled(model.isNotifySaving)
    }
}

/// 알림 묻기 본문: 종 아이콘, 제목, 설명, 알림 시간 고르기, 고르는 단위 안내.
struct NotifyAskBody: View {
    let model: SummaryModel

    var body: some View {
        VStack(spacing: DSSpacing.s4) {
            VStack(spacing: DSSpacing.s3) {
                DSIconTile(size: 56) {
                    // 종은 숫자 역할의 크기에 굵기만 보통으로.
                    Image(systemName: "bell")
                        .dsTextStyle(.number)
                        .fontWeight(.regular)
                }
                Text(.summaryNotifyTitle)
                    .dsTextStyle(.screenTitle)
                Text(.summaryNotifyBody)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .multilineTextAlignment(.center)
            VStack(spacing: 0) {
                Button {
                    model.toggleNotifyWheel()
                } label: {
                    HStack {
                        Text(.summaryNotifyTime).foregroundStyle(DSColor.ink)
                        Spacer()
                        Text(model.notifyTimeText).monospacedDigit()
                    }
                    .frame(minHeight: DSSpacing.tapMin)
                    .padding(.vertical, DSSpacing.s1)
                }
                .padding(.horizontal, DSSpacing.s4)
                if model.isNotifyWheelOpen {
                    ReviewTimeWheel(
                        time: Binding(get: { model.notifyTime }, set: { model.pickNotifyTime($0) }),
                        minuteOptions: model.notifyMinuteOptions
                    )
                    .transition(DSTransition.reveal)
                }
            }
            // 시트 바탕이 종이색이라 칸은 카드 면으로 띄운다.
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
            Text(model.notifyStepText)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }
}

/// 알림 묻기의 아래 바: 오류 문구, 좋아요, 나중에. 요청이 도는 동안 둘 다 막는다.
struct NotifyAskBar: View {
    let model: SummaryModel

    var body: some View {
        if let error = model.notifyError {
            DSInlineError(error, alignment: .center)
        }
        Button(String(localized: .summaryNotifyAccept)) { Task { await model.acceptNotify() } }
            .dsPrimary(fullWidth: true)
            .disabled(model.isNotifySaving)
        Button(String(localized: .summaryNotifyDecline)) { Task { await model.declineNotify() } }
            .dsText()
            .disabled(model.isNotifySaving)
    }
}
