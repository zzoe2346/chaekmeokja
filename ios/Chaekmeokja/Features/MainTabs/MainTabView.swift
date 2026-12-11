import DesignSystem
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
        // 찍기·독서 화면(cover)이 닫힐 때마다 다시 받는다. 온보딩처럼 처음 받을 때 문장이 아직 없었으면
        // 빈 첫 쪽이 남아, 문장 탭을 열 때 빈 화면이 잠깐 보였다가 바뀐다.
        .task(id: appModel.cover == nil) {
            guard appModel.cover == nil else { return }
            await dataStore.prefetchHighlights()
        }
        // 세션 화면이 닫히며 남긴 안내(서랍에 넣었어요, 독서를 찾지 못했어요)는 화면 가운데 캡슐로 잠깐 뜬다.
        .dsNotice(appModel.libraryNotice, systemImage: appModel.libraryNoticeImage) { appModel.clearLibraryNotice() }
        // 스캔과 세션은 전체 화면 하나다. 스캔 → 문장 고르기는 닫혔다 다시 뜨지 않고 안에서 흐려지며 바뀐다.
        .fullScreenCover(item: sessionBinding) { cover in
            CoverContent(initial: cover)
        }
        .sheet(isPresented: drawerPresented, onDismiss: { appModel.drawer.didDismiss() }) {
            DrawerView(model: appModel.drawer)
        }
        // 카드 한 장 보고 돌아가는 짧은 화면이라 큰 시트로 띄운다(HIG Modality).
        .sheet(item: Self.reviewCardBinding(appModel)) { card in
            ReviewCardView(model: card)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        // 게스트가 처음 찍기 직전에 한 번 받는 약관. 동의하면 시트가 닫힌 뒤 찍기를 연다.
        .sheet(
            isPresented: $appModel.isCaptureAgreementPresented,
            onDismiss: { appModel.captureAgreementDismissed() }
        ) {
            AgreementView(appModel: appModel, urlOpener: appModel.urlOpener, mode: .beforeCapture)
                .presentationDetents([.medium, .large])
        }
        // 처음 한 번 안내(홈 스캔 버튼, 서재, 문장 탭). 탭 바까지 덮는다.
        .overlay { TabTipOverlay() }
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

    private var drawerPresented: Binding<Bool> {
        let drawer = appModel.drawer
        return Binding(get: { drawer.isPresented }, set: { drawer.isPresented = $0 })
    }

    /// 스캔과 세션은 시스템 손짓으로 닫지 않는다. 닫는 것은 화면 안의 버튼(카메라 닫기, 독서 끝,
    /// 더 보기의 이 독서 취소)뿐이다(SES-03).
    private var sessionBinding: Binding<AppModel.Cover?> {
        Binding(
            get: { appModel.cover },
            set: { cover in
                if cover == nil, appModel.presentedSession != nil { appModel.dismissSession() }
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
                    beforeCapture: { [appModel] in appModel.requireAgreementBeforeCapture(then: $0) },
                    needsAgreement: { [appModel] in appModel.needsAgreementBeforeCapture },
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

/// 탭 위 전체 화면의 내용. 스캔과 세션 사이는 흐려지며 바뀐다(한 번).
/// 전체 화면이 내려가며 닫히는 동안에는 마지막 내용을 그대로 그린다.
private struct CoverContent: View {
    @Environment(AppModel.self) private var appModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var shown: AppModel.Cover

    init(initial: AppModel.Cover) {
        _shown = State(initialValue: initial)
    }

    var body: some View {
        ZStack {
            switch shown {
            case .scan(let scan):
                ScanView(model: scan)
                    .transition(DSTransition.fade)
            case .session(let route):
                SessionFlowView(route: route)
                    .transition(DSTransition.fade)
            case .intro:
                IntroVideoView { appModel.finishIntro() }
                    .transition(DSTransition.fade)
            }
        }
        .dsAnimation(value: shown.isScan)
        // 영상만 어둡게 그린다. 전체 화면의 뿌리에 두어, 영상이 끝나면 상태 막대 글자도 원래 색으로 돌아온다.
        .environment(\.colorScheme, shown.isScan == 2 ? .dark : colorScheme)
        .onChange(of: appModel.cover) { _, cover in
            if let cover { shown = cover }
        }
    }
}

extension AppModel.Cover {
    /// 안의 내용 종류. 바뀌면 흐려지며 바꾼다.
    fileprivate var isScan: Int {
        switch self {
        case .scan: 0
        case .session: 1
        case .intro: 2
        }
    }
}
