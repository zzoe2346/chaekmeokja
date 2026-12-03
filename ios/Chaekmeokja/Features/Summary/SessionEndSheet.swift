import DesignSystem
import SwiftUI

/// 독서를 마친 뒤 끝 시트(SEO-208). 요약의 "닫기"로 뜨고, 알림을 물어야 할 때만 알림 묻기 한 장이다.
/// 감상은 되짚어 보기 바로 뒤 울림 장(`FeelingStepView`, SEO-275)에서 남긴다.
/// 닫기와 아래로 밀어 닫기는 "나중에"와 같게 끝낸다.
/// 시트가 다 닫힌 뒤 세션 화면을 닫는 것은 띄운 쪽(`SummaryView`의 `onDismiss`)이 한다.
struct SessionEndSheet: View {
    let model: SummaryModel

    var body: some View {
        DSPromptSheet(
            close: DSPromptSheet.Close(label: String(localized: .summaryEndClose)) {
                Task { await model.dismissEndSheet() }
            }
        ) {
            NotifyAskBody(model: model)
        } bar: {
            NotifyAskBar(model: model)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.isNotifySaving)
    }
}
