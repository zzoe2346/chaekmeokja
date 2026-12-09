import DesignSystem
import SwiftUI

/// 복습 카드(S16, 오늘의 문장). 내용은 문장 상세와 같은 화면이고 제목과 따옴표, 위 막대 닫기만 다르다.
struct ReviewCardView: View {
    @Bindable var model: ReviewCardModel

    var body: some View {
        NavigationStack(path: $model.path) {
            // 문장, 원본, 울림·한 줄 감상, 연관 있는 문장, 더 보기 메뉴가 문장 상세와 같다.
            // 불러오는 중·지움·실패도 문장 상세가 그린다.
            HighlightDetailView(id: model.highlightId, presentation: .today(title: model.header))
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { model.close() }
                            .accessibilityLabel(String(localized: .reviewCardDismiss))
                    }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path)
        // 시트 바탕은 종이색. 흰 바탕이면 흰 카드가 묻힌다(SEO-256).
        .presentationBackground(DSColor.bg)
    }
}
