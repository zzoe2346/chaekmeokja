import DesignSystem
import SwiftUI

/// 독서를 마친 뒤 끝 시트. 요약의 "닫기"로 뜨고, 알림을 물어야 할 때만 알림 묻기 한 장이다.
/// 울림은 되짚어 보기에서 문장을 고르며 남긴다.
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
        // .medium은 단위 안내 줄이 처음부터 잘린다. 본문 전체가 보이는 높이로 연다.
        .presentationDetents([.fraction(0.7), .large])
        .presentationDragIndicator(.visible)
        // 유리 바탕이면 뒤 결산의 초록 "마치기"가 "나중에" 뒤로 비친다. 종이색으로 막는다.
        .presentationBackground(DSColor.bg)
        .interactiveDismissDisabled(model.isNotifySaving)
    }
}
