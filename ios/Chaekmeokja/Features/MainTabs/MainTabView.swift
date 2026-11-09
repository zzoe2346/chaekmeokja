import SwiftUI

/// 탭 3개. 서재는 `LibraryView`, 문장은 `MySentencesView`, 해보기는 `ActionListView`.
struct MainTabView: View {
    @Environment(AppModel.self) private var appModel

    var body: some View {
        @Bindable var appModel = appModel
        TabView(selection: $appModel.selectedTab) {
            ForEach(MainTab.allCases, id: \.self) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    content(for: tab)
                }
            }
        }
        .fullScreenCover(item: reviewCardBinding) { card in
            ReviewCardView(model: card)
        }
        .fullScreenCover(item: sessionBinding) { route in
            SessionFlowView(route: appModel.presentedSession ?? route)
        }
    }

    /// 세션 화면은 시스템 손짓으로 닫지 않는다. 닫는 것은 세션 화면 안의 버튼뿐이다(SES-03).
    private var sessionBinding: Binding<SessionRoute?> {
        Binding(
            get: { appModel.presentedSession },
            set: { route in
                if route == nil { appModel.dismissSession() }
            }
        )
    }

    /// 카드를 아래로 밀어 닫아도 "확인"과 같이 서재로.
    private var reviewCardBinding: Binding<ReviewCardModel?> {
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
        case .library:
            LibraryView(
                model: LibraryModel(
                    libraryAPI: appModel.libraryAPI,
                    cache: appModel.libraryCache,
                    userID: appModel.userID ?? "",
                    isSignedIn: { [appModel] in appModel.state == .main },
                    booksAPI: appModel.booksAPI,
                    bookAddAPI: appModel.bookAddAPI,
                    bookTitleMaxLength: appModel.config?.bookTitleMaxLength,
                    bookAuthorMaxLength: appModel.config?.bookAuthorMaxLength,
                    openReviewCard: { [appModel] in appModel.openReviewCard(highlightId: $0, reviewId: $1) },
                    sessionStartAPI: appModel.sessionStartAPI,
                    presentSession: { [appModel] in appModel.presentSession($0) }
                )
            )
        case .highlights:
            MySentencesView()
        case .actions:
            ActionListView(model: ActionListModel(actionsAPI: appModel.actionsAPI))
        }
    }
}
