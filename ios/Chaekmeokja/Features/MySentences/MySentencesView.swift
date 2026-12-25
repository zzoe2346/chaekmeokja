import APIClient
import DesignSystem
import SwiftUI

/// 내 문장(S12). 모양은 `D-Merged`·`Quote-Mark` 1안(분위기 시안 캔버스), `v2-MySentences`, `v2-MySentencesA`, `v2-MySentencesEmpty`, `v2-LoadError` 보드.
///
/// 다른 폴더가 `MySentencesView(bookId:)`로 한 책으로 거른 채 연다. 문장 탭은 nil로 연다.
/// 문장 탭(`bookId` nil)은 제 `NavigationStack`을 갖고, 한 책으로 연 것은 부른 쪽 스택에 S13을 쌓는다.
struct MySentencesView: View {
    let bookId: String?
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @Environment(\.openHighlight) private var openInParent
    @State private var model: MySentencesModel?

    init(bookId: String? = nil) {
        self.bookId = bookId
    }

    var body: some View {
        Group {
            if let model {
                if bookId == nil {
                    @Bindable var model = model
                    NavigationStack(path: $model.path) {
                        screen(model, open: { model.openHighlight(id: $0.highlightId) })
                            .appRouteDestinations()
                    }
                    .appRouteEnvironment(path: $model.path)
                } else {
                    // 부른 쪽 스택(서재 등)이 S13 목적지와 `openHighlight`를 갖는다.
                    screen(model, open: openInParent)
                }
            } else if bookId == nil {
                // 문장 탭은 모델이 생기기 전에도 쇼츠 모양으로 기다린다.
                ShortsLoadingPage(paletteIndex: MySentencesModel.savedPaletteIndex(.standard))
            } else {
                DSLoadingState()
                    .background(DSColor.bg)
            }
        }
        // 모델이 생겨 돌림표에서 화면으로 바뀔 때도 다른 단계처럼 흐려진다.
        .dsAnimation(value: model == nil)
        .task {
            let model =
                self.model
                ?? MySentencesModel(
                    store: dataStore,
                    bookId: bookId
                )
            self.model = model
            await model.onAppear()
        }
        // 서재(LibraryView)와 같이, 세션 화면이 닫히면 새 문장을 받는다. 아직 열지 않은 탭이면 모델이 없어 처음 열 때 받는다.
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed { Task { await model?.sessionDidClose() } }
        }
    }

    private func screen(_ model: MySentencesModel, open: @escaping @MainActor (HighlightRoute) -> Void) -> some View {
        MySentencesContent(model: model, open: open)
            .navigationTitle(String(localized: .mySentencesTitle))
            // 한 책으로 연 것은 작은 제목(IOS-28). 문장 탭의 큰 제목은 안쪽 `tabTitle`이 윗줄 왼쪽에 둔다.
            .navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)
    }
}

private struct MySentencesContent: View {
    @Bindable var model: MySentencesModel
    let open: @MainActor (HighlightRoute) -> Void
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @State private var likes = SentenceLikes.shared
    /// 쇼츠에서 지금 보는 장. 모아 보기에서 카드를 누르면 그 문장으로 옮긴다.
    @State private var pageId: String?
    /// 모아 보기 시트.
    @State private var isCollectionShown = false
    /// 모아 보기 시트의 검색창이 열렸는지.
    @State private var isSearchActive = false
    /// 마지막으로 본 `model.listResetNumber`. 바뀌었으면 사람이 책·순서·검색어를 바꾼 것이라 첫 장부터.
    @State private var seenResetNumber = 0
    /// 모아 보기를 열 때 보던 장. 검색이 쇼츠 줄을 바꾸니, 닫고 다시 받으면 이 장으로 돌아간다.
    @State private var returnPageId: String?
    /// 검색 결과에서 고른 문장. 시트가 다 닫힌 뒤 상세를 연다.
    @State private var pendingOpenId: String?
    /// 감상 시트를 연 문장.
    @State private var noteTarget: NoteTarget?

    var body: some View {
        content
            // 로딩과 실패에도 목록과 같은 회색 묶음 배경
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
            // 한 책으로 연 목록은 검색창을 그대로 둔다.
            .modifier(SearchField(isShown: model.bookId != nil && model.showsTools, text: searchBinding))
            // 불러오는 중, 실패, 빈 상태, 목록 사이를 흐려지며 바꾼다. 같은 화면 안 단계다.
            .dsPhaseTransition(model.phase, model.emptyState == nil)
            .sheet(isPresented: $model.isBookSheetPresented) {
                BookFilterSheet(model: model)
            }
            .sheet(isPresented: $isCollectionShown, onDismiss: closeCollection) {
                collection
            }
            .sheet(item: $noteTarget) { target in
                SentenceNoteSheet(
                    model: SentenceNoteModel(
                        id: target.id, store: dataStore, memoMaxLength: appModel.config?.feelingMemoMaxLength))
            }
            // 쇼츠에는 큰 제목과 윗줄을 두지 않는다(유튜브 쇼츠 탭처럼). 빈 상태와 불러오는 중에는 큰 제목.
            // 문장 탭을 불러오는 중에도 쇼츠 모양이라 큰 제목과 윗줄을 숨긴다.
            .tabTitle(
                String(localized: .mySentencesTitle),
                isShown: model.bookId == nil && !model.showsShorts && !model.showsShortsLoading
            )
            .toolbar(model.showsShorts || model.showsShortsLoading ? .hidden : .automatic, for: .navigationBar)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            if model.showsShortsLoading {
                ShortsLoadingPage(paletteIndex: model.loadingPaletteIndex)
            } else {
                DSLoadingState()
            }
        case .failed, .notFound:
            if let failure = model.failure {
                LoadFailedState(title: failure.title) { Task { await model.retry() } }
            }
        case .loaded:
            if !model.showsTools, let empty = model.emptyState {
                // 세 탭 빈 상태와 같은 틀: 카드 없이 가운데, 다음 할 일 하나.
                // 목록 밖이라도 당겨 새로 고칠 수 있게 스크롤 뷰에 담는다.
                ScrollView {
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "quote.opening") {
                        Button(String(localized: .mySentencesGoToLibrary), systemImage: "house") {
                            appModel.selectedTab = .home
                        }
                        .dsCapsule()
                    }
                    .containerRelativeFrame(.vertical)
                }
                .refreshable { await model.refresh() }
            } else if model.showsShorts {
                pages
            } else {
                list { open(HighlightRoute(highlightId: $0.id)) }
            }
        }
    }

    /// 쇼츠. 한 화면에 문장 하나, 위아래로 한 장씩 넘긴다.
    /// 장은 화면 위아래 끝(상태 표시줄과 탭 바 뒤)까지 차고, 책 거르기·돋보기·모아 보기 한 줄이 그 위에 뜬다.
    @ViewBuilder
    private var pages: some View {
        if model.displayedRows.isEmpty, let empty = model.emptyState {
            // 고른 책에 문장이 없으면 빈 상태. 위 한 줄은 그대로 둬 다른 책을 고를 수 있다.
            DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "quote.opening")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .overlay(alignment: .top) { pageTopBar }
        } else {
            shortsScroll
        }
    }

    private var shortsScroll: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.displayedRows) { row in
                        SentencePage(
                            row: row,
                            likes: likes,
                            topInset: proxy.safeAreaInsets.top + DSSpacing.tapMin,
                            bottomInset: proxy.safeAreaInsets.bottom,
                            onOpen: { open(HighlightRoute(highlightId: row.id)) },
                            onNote: { noteTarget = NoteTarget(id: row.id) }
                        )
                        .containerRelativeFrame(.vertical)
                        .task { await model.rowDidAppear(id: row.id) }
                    }
                    if model.isLoadingMore || model.loadMoreMessage != nil {
                        moreFooter
                            .padding(.horizontal, DSSpacing.s4)
                            .padding(.vertical, DSSpacing.s5)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollPosition(id: $pageId)
            .onChange(of: model.displayedRows.map(\.id)) { old, ids in
                // 검색을 닫고 다시 받았으면 모아 보기를 열 때 보던 장으로 돌아간다.
                if let back = returnPageId, !model.isShowingSearchResults, ids.contains(back) {
                    pageId = back
                    returnPageId = nil
                } else if model.listResetNumber != seenResetNumber || !ids.contains(pageId ?? "") {
                    // 책이나 순서, 검색어를 바꾸면 첫 장부터. 다시 받거나 다음 쪽을 더 받을 때는 보던 장 그대로.
                    pageId = ids.first
                }
                seenResetNumber = model.listResetNumber
            }
            .onAppear {
                seenResetNumber = model.listResetNumber
                if pageId == nil { pageId = model.displayedRows.first?.id }
            }
            // 보는 장의 책 색을 남겨, 다음에 탭을 열 때 불러오는 중 바탕으로 쓴다.
            .onChange(of: currentPaletteIndex, initial: true) { _, index in
                if let index { model.rememberPage(paletteIndex: index) }
            }
            .scrollTargetBehavior(.paging)
            .scrollIndicators(.hidden)
            .scrollEdgeEffectHidden(true, for: .top)
            // 장의 책 색이 상태 표시줄 뒤와 탭 바 뒤까지 찬다. 글과 버튼은 두 자리 안쪽에 놓는다.
            .ignoresSafeArea(edges: .vertical)
            .overlay(alignment: .top) { pageTopBar }
        }
    }

    /// 지금 보는 장의 책 색 번호. 장이 없으면 nil.
    private var currentPaletteIndex: Int? {
        let rows = model.displayedRows
        return (rows.first { $0.id == pageId } ?? rows.first)?.paletteIndex
    }

    /// 쇼츠 위 한 줄: 책 거르기, 돋보기, 모아 보기. 장마다 바탕색이 달라 유리 캡슐 위에 둔다.
    private var pageTopBar: some View {
        GlassEffectContainer {
            HStack(spacing: DSSpacing.s2) {
                bookChip
                    .padding(.horizontal, DSSpacing.s3)
                    .frame(minHeight: DSSpacing.tapMin)
                    .glassEffect(.regular.interactive(), in: .capsule)
                Spacer(minLength: 0)
                HStack(spacing: 0) {
                    topIcon("magnifyingglass", label: String(localized: .mySentencesPageSearch)) {
                        isSearchActive = true
                        openCollection()
                    }
                    topIcon("list.bullet", label: String(localized: .mySentencesCollectionTitle)) {
                        openCollection()
                    }
                    .tipAnchor(.shortsList)
                }
                .padding(.horizontal, DSSpacing.s1)
                .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        // 윗줄은 시스템 툴바처럼 가장 큰 글자에서 더 커지지 않는다. 커지면 아이콘이 캡슐을 넘고 문장을 가린다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, DSSpacing.s4)
    }

    private func topIcon(_ systemImage: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .foregroundStyle(DSColor.ink)
                .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                .contentShape(.rect)
        }
        .accessibilityLabel(label)
    }

    /// 모아 보기 시트: 목록 카드. 카드를 누르면 시트를 닫고 쇼츠가 그 문장으로 넘어간다.
    /// 검색 결과는 지금 쇼츠에 없을 수 있어 상세를 연다.
    private var collection: some View {
        NavigationStack {
            list { row in
                isCollectionShown = false
                if model.isShowingSearchResults {
                    pendingOpenId = row.id
                } else {
                    pageId = row.id
                }
            }
            .navigationTitle(String(localized: .mySentencesCollectionTitle))
            .navigationBarTitleDisplayMode(.inline)
            .searchable(
                text: searchBinding, isPresented: $isSearchActive,
                prompt: String(localized: .mySentencesSearchPrompt)
            )
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { isCollectionShown = false }
                        .accessibilityLabel(String(localized: .commonClose))
                }
            }
        }
        .presentationDragIndicator(.visible)
    }

    private func openCollection() {
        returnPageId = pageId
        isCollectionShown = true
    }

    /// 시트가 다 닫히면 검색을 끝낸다(쇼츠는 다시 모든 문장). 검색 결과에서 고른 문장이 있으면 그 상세를 연다.
    private func closeCollection() {
        isSearchActive = false
        // 검색하지 않았으면 쇼츠 줄이 그대로니 돌아갈 장도 필요 없다.
        if model.searchText.isEmpty { returnPageId = nil }
        model.closeSearch()
        if let id = pendingOpenId {
            pendingOpenId = nil
            open(HighlightRoute(highlightId: id))
        }
    }

    /// 다음 쪽을 받는 동안 작은 돌림표, 실패하면 실패 줄.
    @ViewBuilder
    private var moreFooter: some View {
        if model.isLoadingMore {
            DSLoadingMoreRow()
        } else if let message = model.loadMoreMessage {
            HStack {
                Text(message).foregroundStyle(DSColor.inkSecondary)
                Spacer()
                Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.retryMore() } }
                    .dsCapsule()
            }
            .dsTextStyle(.body)
        }
    }

    /// 순서(최근 순, 섞어서)를 고르는 풀다운. 문장 탭에만.
    private var orderMenu: some View {
        Menu {
            // 고른 순서에 체크가 붙는다.
            Picker(
                String(localized: .mySentencesOrderSection),
                selection: Binding(get: { model.isShuffled }, set: { model.setShuffled($0) })
            ) {
                Label(String(localized: .mySentencesOrderRecent), systemImage: "clock").tag(false)
                Label(String(localized: .mySentencesOrderShuffled), systemImage: "shuffle").tag(true)
            }
            .pickerStyle(.inline)
        } label: {
            // 풀다운 버튼은 글자 뒤에 화살표(HIG Pull-down buttons).
            HStack(spacing: DSSpacing.s1) {
                Text(model.orderMenuTitle)
                Image(systemName: "chevron.down").imageScale(.small)
            }
        }
        .dsText()
    }

    private var searchBinding: Binding<String> {
        Binding(
            get: { model.searchText },
            set: { model.updateSearchText($0) }
        )
    }

    private func list(onTap: @escaping @MainActor (MySentencesModel.Row) -> Void) -> some View {
        DSErrorHost(model.searchError) { list(error: $0, onTap: onTap) }
    }

    private func list(
        error: DSInlineError?, onTap: @escaping @MainActor (MySentencesModel.Row) -> Void
    ) -> some View {
        List {
            Section {
                error
                if let empty = model.emptyState {
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "quote.opening")
                        // 빈 상태는 목록 줄이 아니다. 줄 구분선과 줄 배경을 그리지 않는다.
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                ForEach(model.displayedRows) { row in
                    Button {
                        onTap(row)
                    } label: {
                        // 쇼츠 장과 같은 부품, 같은 차례: 문장(최대 4줄) → 울림 → 한 줄 감상(2줄) → 출처 줄.
                        VStack(alignment: .leading, spacing: DSSpacing.s2) {
                            // 문장 글자는 DS 문장 줄. 출처와 날짜는 그 아래가 아니라 맨 아래 출처 줄에 둔다.
                            SentenceRow(text: row.text, source: nil, lineLimit: 4)
                            SentenceFeelingParts(row: row, noteColor: DSColor.inkSecondary, noteLineLimit: 2)
                            SentenceSourceLine(row: row, ink: DSColor.ink, inkSecondary: DSColor.inkTertiary)
                                .padding(.top, DSSpacing.s1)
                        }
                        .padding(.horizontal, DSSpacing.s5)
                        .padding(.vertical, DSSpacing.s4)
                        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                        .dsCardShadow()
                    }
                    .buttonStyle(.plain)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    // 목록 칸이 이미 좌우 16pt를 띄운다. 줄 여백을 더하면 카드가 검색창보다 안쪽에 선다.
                    .listRowInsets(EdgeInsets(top: DSSpacing.s2, leading: 0, bottom: DSSpacing.s2, trailing: 0))
                    .task { await model.rowDidAppear(id: row.id) }
                }
                // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표. 실패하면 같은 자리에 실패 줄.
                moreFooter
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            } header: {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    listHeader
                    // 검색 중에는 머리 아래 "검색 결과".
                    if model.isShowingSearchResults {
                        DSSectionHeader(model.header)
                    }
                }
            }
        }
        .dsListBackground()
        // 서재와 같은 기본 목록 모양.
        .refreshable { await model.refresh() }
    }

    /// 목록 머리: 문장 탭(모아 보기)은 순서⌄, 한 책으로 연 것은 책⌄. 오른쪽에 개수.
    /// 가장 큰 글자에서 한 줄에 들어가지 않으면 위아래로 놓는다.
    private var listHeader: some View {
        ViewThatFits(in: .horizontal) {
            HStack {
                headerPicker
                Spacer()
                headerCount
            }
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                headerPicker
                headerCount
            }
        }
    }

    @ViewBuilder
    private var headerPicker: some View {
        if model.showsOrderMenu { orderMenu } else { bookChip }
    }

    @ViewBuilder
    private var headerCount: some View {
        if let count = model.countText {
            Text(count)
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.inkSecondary)
        }
    }

    private var bookChip: some View {
        Button {
            Task { await model.openBookSheet() }
        } label: {
            // 풀다운 버튼은 글자 뒤에 화살표(HIG Pull-down buttons).
            HStack(spacing: DSSpacing.s1) {
                Text(model.chipTitle)
                Image(systemName: "chevron.down").imageScale(.small)
            }
        }
        .dsText()
    }
}

/// 검색창은 찾을 문장이 있을 때만 둔다.
private struct SearchField: ViewModifier {
    let isShown: Bool
    let text: Binding<String>

    func body(content: Content) -> some View {
        if isShown {
            content.searchable(text: text, prompt: String(localized: .mySentencesSearchPrompt))
        } else {
            content
        }
    }
}

/// 문장 탭을 불러오는 중. 쇼츠 장과 같은 전체 화면 책 색 면에 돌림표만 조용히 둔다.
/// 바탕은 마지막으로 본 장의 책 색이라, 목록이 오면 같은 색 장으로 이어진다.
private struct ShortsLoadingPage: View {
    let paletteIndex: Int

    var body: some View {
        DSLoadingState()
            .tint(BookCoverPalette.heroInkSecondary(at: paletteIndex))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { BookCoverPalette.heroBackground(at: paletteIndex).ignoresSafeArea() }
    }
}

/// 감상 시트를 연 문장(`sheet(item:)`).
private struct NoteTarget: Identifiable {
    let id: String
}
