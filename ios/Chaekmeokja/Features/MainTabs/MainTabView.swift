import SwiftUI

/// 탭 4개. 홈은 `LibraryView`, 서재는 `ShelfView`, 문장은 `MySentencesView`, 기록은 `StatsView`.
struct MainTabView: View {
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore

    var body: some View {
        @Bindable var appModel = appModel
        TabView(selection: tabSelection) {
            Tab(MainTab.home.title, systemImage: MainTab.home.systemImage, value: TabSlot.main(.home)) {
                content(for: .home)
            }
            Tab(MainTab.library.title, systemImage: MainTab.library.systemImage, value: TabSlot.main(.library)) {
                content(for: .library)
            }
            Tab(MainTab.highlights.title, systemImage: MainTab.highlights.systemImage, value: TabSlot.main(.highlights))
            {
                content(for: .highlights)
            }
            Tab(MainTab.stats.title, systemImage: MainTab.stats.systemImage, value: TabSlot.main(.stats)) {
                content(for: .stats)
            }
            // 탭 묶음과 떨어진 오른쪽 원. 누르면 탭을 바꾸지 않고 스캔 카메라를 띄운다.
            Tab(String(localized: .scanTab), systemImage: "text.viewfinder", value: TabSlot.scan, role: Self.scanRole) {
                Color.clear
            }
        }
        // 문장 탭 첫 쪽을 미리 받아, 처음 열 때 불러오는 중 없이 쇼츠를 보인다. 로그인할 때마다 탭이 새로 생겨 다시 받는다.
        .task { await dataStore.prefetchHighlights() }
        .fullScreenCover(item: scanBinding, onDismiss: { appModel.scanDidDismiss() }) { scan in
            ScanView(model: scan)
        }
        .sheet(isPresented: drawerPresented, onDismiss: { appModel.drawer.didDismiss() }) {
            DrawerView(model: appModel.drawer)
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

    /// 스캔 버튼의 자리. iOS 27은 검색이 아닌 동작용 떨어진 자리(`.prominent`), iOS 26은 검색 자리를 빌린다.
    private static var scanRole: TabRole {
        if #available(iOS 27.0, *) { .prominent } else { .search }
    }

    /// 탭 바의 자리. 네 탭과 스캔 버튼.
    enum TabSlot: Hashable {
        case main(MainTab)
        case scan
    }

    /// 스캔 자리를 고르면 탭은 그대로 두고 스캔을 연다.
    private var tabSelection: Binding<TabSlot> {
        Binding(
            get: { .main(appModel.selectedTab) },
            set: { slot in
                switch slot {
                case .main(let tab): appModel.selectedTab = tab
                case .scan: appModel.openScan()
                }
            }
        )
    }

    /// 스캔은 시스템 손짓으로 닫지 않는다. 닫는 것은 카메라의 닫기와 버리기뿐이다.
    private var scanBinding: Binding<ScanModel?> {
        Binding(get: { appModel.scan }, set: { _ in })
    }

    private var drawerPresented: Binding<Bool> {
        let drawer = appModel.drawer
        return Binding(get: { drawer.isPresented }, set: { drawer.isPresented = $0 })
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
        case .stats:
            StatsView()
        }
    }
}
