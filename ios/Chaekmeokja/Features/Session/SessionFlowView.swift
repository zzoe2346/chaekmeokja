import DesignSystem
import SwiftUI

/// 독서 세션 화면(전체 화면, 탭 숨김). `SessionRoute`에 따라 그린다.
struct SessionFlowView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    let route: SessionRoute

    var body: some View {
        // 단계가 바뀌면 겹쳐 흐려지며(크로스페이드) 바뀐다. 네 단계는 같은 배경이라 이음새가 없고,
        // 되짚어 보기와 해보기 제안 사이의 울림 장만 검은 바탕이다(SEO-275).
        // 흐름은 앞으로만 가서 뒤로 가기는 없다.
        ZStack {
            step
                .id(route)
                .transition(.opacity)
        }
        .dsAnimation(value: route)
    }

    @ViewBuilder
    private var step: some View {
        switch route {
        case .reading(let sessionId):
            ReadingView(
                model: ReadingModel(
                    sessionId: sessionId,
                    sessionAPI: appModel.sessionReadingAPI,
                    store: dataStore,
                    uploadQueue: appModel.uploadQueue,
                    onRoute: { [appModel] next in appModel.routeSession(next) },
                    onNotFound: { [appModel] in appModel.closeSession(notice: String(localized: .sessionNotFound)) },
                    config: { [appModel] in appModel.config },
                    openURL: { url in UIApplication.shared.open(url) },
                    triggerUploads: { [appModel] in appModel.triggerUploads() },
                    cancelAPI: appModel.sessionCancelAPI,
                    onCancelled: { [appModel] in appModel.dismissSession() }
                )
            )
            .id(sessionId)
        case .review(let sessionId):
            ReviewView(
                model: ReviewModel(
                    sessionId: sessionId,
                    reviewAPI: appModel.reviewAPI,
                    photosAPI: appModel.photosAPI,
                    imageLoader: appModel.photoLoader,
                    uploadQueue: appModel.uploadQueue,
                    onClose: { [appModel] in appModel.closeSession(notice: nil) },
                    sentencesAPI: appModel.reviewSentencesAPI,
                    config: { [appModel] in appModel.config },
                    saveAPI: appModel.reviewSaveAPI,
                    onRoute: { [appModel] next in appModel.routeSession(next) },
                    openURL: { url in UIApplication.shared.open(url) },
                    triggerUploads: { [appModel] in appModel.triggerUploads() }
                )
            )
            .id(sessionId)
        case .feeling(let sessionId, let highlightIds, let next):
            FeelingStepView(
                model: FeelingStepModel(
                    sessionId: sessionId,
                    highlightIds: highlightIds,
                    next: next,
                    store: dataStore,
                    onRoute: { [appModel] next in appModel.routeSession(next) },
                    config: { [appModel] in appModel.config }
                )
            )
            .id(sessionId)
        case .action(let sessionId):
            ActionSuggestView(
                model: ActionSuggestModel(
                    sessionId: sessionId,
                    suggestionAPI: appModel.actionSuggestionAPI,
                    summaryAPI: appModel.sessionSummaryAPI,
                    onRoute: { [appModel] next in appModel.routeSession(next) },
                    onClose: { [appModel] notice in appModel.closeSession(notice: notice) },
                    config: { [appModel] in appModel.config }
                )
            )
            .id(sessionId)
        case .summary(let sessionId):
            SummaryView(
                model: SummaryModel(
                    sessionId: sessionId,
                    summaryAPI: appModel.sessionSummaryAPI,
                    sessionAPI: appModel.sessionReadingAPI,
                    store: dataStore,
                    onClose: { [appModel] notice in appModel.closeSession(notice: notice) },
                    meAPI: appModel.meAPI,
                    settingsAPI: appModel.settingsAPI,
                    notificationAuthorizer: appModel.notificationAuthorizer,
                    registerPush: { [appModel] in appModel.pushRegistrar.registerAfterPermission() },
                    config: { [appModel] in appModel.config }
                )
            )
            .id(sessionId)
        }
    }
}
