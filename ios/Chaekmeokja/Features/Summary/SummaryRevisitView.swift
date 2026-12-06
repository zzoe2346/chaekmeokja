import SwiftUI

/// 책 상세의 독서 기록 줄로 여는 지난 독서의 결산. 독서 직후 결산(`SummaryView`)을 다시 보기로 그린다.
/// 알림 묻기 같은 독서 직후의 일은 하지 않고, 아래 "닫기"로 책 상세에 돌아간다. 공유하기는 그대로 쓴다.
struct SummaryRevisitView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    let sessionId: String
    let onClose: @MainActor () -> Void

    var body: some View {
        SummaryView(
            model: SummaryModel(
                sessionId: sessionId,
                summaryAPI: appModel.sessionSummaryAPI,
                sessionAPI: appModel.sessionReadingAPI,
                store: dataStore,
                onClose: { [onClose] _ in onClose() },
                config: { [appModel] in appModel.config },
                isRevisit: true
            )
        )
        .id(sessionId)
    }
}
