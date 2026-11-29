import DesignSystem
import SwiftUI

/// 독서를 마친 뒤 끝 시트 하나(SEO-208). 요약의 "닫기"로 떠서 그 안에서 단계가 넘어간다.
/// 감상(방금 확정한 문장마다 한 장) → 알림 묻기(`SummaryModel`이 물어야 한다고 정했을 때만).
/// 위에 닫기와 단계 점, 아래 바는 단계마다 주요 버튼 하나와 글자 버튼 하나.
/// 닫기와 아래로 밀어 닫기는 쓰던 한 줄 감상을 저장하고, 알림 묻기는 "나중에"와 같게 끝낸다.
/// 시트가 다 닫힌 뒤 세션 화면을 닫는 것은 띄운 쪽(`SummaryView`의 `onDismiss`)이 한다.
struct SessionEndSheet: View {
    let model: SummaryModel
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        DSPromptSheet(
            close: DSPromptSheet.Close(label: String(localized: .summaryEndClose)) {
                Task { await model.dismissEndSheet() }
            },
            step: DSPromptSheet.Step(current: model.endStepIndex, total: model.endStepCount)
        ) {
            if let item = model.currentFeelingItem, let editor = model.currentFeelingEditor {
                FeelingStepView(text: item.text, editor: editor)
                    // 장마다 새 뷰로 두어 넘길 때 새 장이 옆에서 밀려 들어온다.
                    .id(item.id)
                    .transition(DSTransition.page(forward: true))
            } else {
                NotifyAskBody(model: model)
                    .transition(DSTransition.page(forward: true))
            }
        } bar: {
            if model.currentFeelingItem != nil {
                Button(String(localized: model.isLastFeeling ? .summaryFeelingDone : .summaryFeelingNext)) {
                    Task { await model.nextFeeling() }
                }
                .dsPrimary(fullWidth: true)
                Button(String(localized: .summaryFeelingSkip)) { model.skipFeelings() }
                    .dsText()
            } else {
                NotifyAskBar(model: model)
            }
        }
        // 감상이 있으면 한 시트 안에서 높이가 바뀌지 않게 크게 둔다. 알림만 물으면 알림 묻기처럼 반부터.
        .presentationDetents(model.feelingItems.isEmpty ? [.medium, .large] : [.large])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled(model.isNotifySaving)
        // 쓰는 중에 앱을 내리면 그때까지 쓴 한 줄 감상을 저장한다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await model.saveCurrentMemo() } }
        }
    }
}
