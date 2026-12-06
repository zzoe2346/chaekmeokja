import SwiftUI

/// 탭 4개. 홈은 `LibraryView`, 서재는 `ShelfView`, 문장은 `MySentencesView`, 해보기는 `ActionListView`.
struct MainTabView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    #if DEBUG
        /// `-screen actions -state deletedToast`가 "실행 취소" 띠를 띄워 둔 해보기 탭 모델(SEO-222). 없으면 새로 만든다.
        @Environment(\.screenActionListModel) private var screenActionListModel
    #endif

    var body: some View {
        @Bindable var appModel = appModel
        TabView(selection: $appModel.selectedTab) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    content(for: tab)
                }
            }
        }
        // 카드 한 장 보고 돌아가는 짧은 화면이라 큰 시트로 띄운다(HIG Modality, QA2-10).
        .sheet(item: Self.reviewCardBinding(appModel)) { card in
            ReviewCardView(model: card)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .fullScreenCover(item: sessionBinding) { route in
            SessionFlowView(route: appModel.presentedSession ?? route)
        }
    }

    /// 세션 화면은 시스템 손짓으로 닫지 않는다. 닫는 것은 세션 화면 안의 버튼(독서 끝, 더 보기의 이 독서 취소)뿐이다(SES-03, SEO-181).
    private var sessionBinding: Binding<SessionRoute?> {
        Binding(
            get: { appModel.presentedSession },
            set: { route in
                if route == nil { appModel.dismissSession() }
            }
        )
    }

    /// 복습 카드나 세션 화면이 서재를 덮고 있는지. 덮여 있으면 사용자 가이드를 미룬다(IOS-31).
    static func libraryIsCovered(_ appModel: AppModel) -> Bool {
        appModel.reviewCard != nil || appModel.presentedSession != nil
    }

    /// 카드를 아래로 밀어 닫아도 X, "확인"과 같이 서재로.
    static func reviewCardBinding(_ appModel: AppModel) -> Binding<ReviewCardModel?> {
        Binding(
            get: { appModel.reviewCard },
            set: { card in
                if card == nil { appModel.closeReviewCard() }
            }
        )
    }

    @ViewBuilder
    private func content(for tab: MainTab) -> some View {
        switch tab {
        case .home:
            LibraryView(
                model: LibraryModel(
                    libraryAPI: appModel.libraryAPI,
                    cache: appModel.libraryCache,
                    userID: appModel.userID ?? "",
                    isSignedIn: { [appModel] in appModel.state == .main },
                    bookAddAPI: appModel.bookAddAPI,
                    bookTitleMaxLength: appModel.config?.bookTitleMaxLength,
                    bookAuthorMaxLength: appModel.config?.bookAuthorMaxLength,
                    bookSearchAPI: appModel.bookSearch,
                    openReviewCard: { [appModel] in appModel.openReviewCard(highlightId: $0, reviewId: $1) },
                    sessionStartAPI: appModel.sessionStartAPI,
                    presentSession: { [appModel] in appModel.presentSession($0) },
                    isCovered: { [appModel] in Self.libraryIsCovered(appModel) },
                    store: dataStore
                )
            )
        case .library:
            ShelfView(
                model: ShelfModel(
                    store: dataStore,
                    bookAddAPI: appModel.bookAddAPI,
                    bookTitleMaxLength: appModel.config?.bookTitleMaxLength,
                    bookAuthorMaxLength: appModel.config?.bookAuthorMaxLength,
                    bookSearchAPI: appModel.bookSearch
                )
            )
        case .highlights:
            MySentencesView()
        case .actions:
            ActionListView(model: actionListModel())
        case .stats:
            StatsView()
        }
    }

    private func actionListModel() -> ActionListModel {
        #if DEBUG
            if let screenActionListModel { return screenActionListModel }
        #endif
        return ActionListModel(store: dataStore)
    }
}
