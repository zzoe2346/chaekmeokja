import APIClient
import DesignSystem
import SwiftUI

/// 홈 탭(S03). 오늘 할 것을 모은다: 읽고 있는 책 히어로, 이어서 하기, 오늘의 문장, 해볼 것, 최근 문장.
/// 모양은 홈 시안(`Main.dc.html`, 디자인 캔버스 9rXWWy9EK9QjZocTCqJcqz). 책을 보는 곳은 서재 탭(`ShelfView`)이다.
/// 화면 모델은 서재 시절부터 쓰던 `LibraryModel`이다(`GET /library`).
struct LibraryView: View {
    @State private var model: LibraryModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    init(model: LibraryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 같은 화면 안 단계다(SEO-209).
                .dsPhaseTransition(model.phase)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                // 쌓인 화면의 뒤로 가기 이름. 홈 위 막대는 감추고 히어로가 앱 이름과 버튼을 그린다.
                .navigationTitle(String(localized: .mainTabHome))
                .toolbar(model.phase == .loaded ? .hidden : .visible, for: .navigationBar)
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) { guideButton }
                    ToolbarItem(placement: .topBarTrailing) { settingsButton }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path, onBookChanged: { model.bookDidChange() })
        .sheet(isPresented: $model.isBookPickerPresented, onDismiss: { model.bookPickerDidDismiss() }) {
            if let bookPicker = model.bookPicker {
                BookPickerSheet(model: bookPicker)
            }
        }
        .sheet(isPresented: $model.isGuidePresented, onDismiss: { model.guideDidDismiss() }) {
            GuideSheet(isFirstTime: model.guideOpensFirstTime)
        }
        .sheet(isPresented: $model.isBookAddPresented, onDismiss: { model.bookAddDidDismiss() }) {
            if let bookAdd = model.bookAdd {
                BookAddView(model: bookAdd)
            }
        }
        .task { await model.onAppear() }
        // 책 상세에서 바꾸고 돌아오면(`bookDidChange`) 다시 부른다. 바뀐 것이 없으면 `onAppear`가 그냥 끝난다.
        .onChange(of: model.path.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.onAppear() } }
        }
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed { Task { await model.sessionDidClose() } }
        }
        .onChange(of: MainTabView.libraryIsCovered(appModel)) { _, isCovered in
            // 알림으로 연 복습 카드나 세션 화면이 닫혀 홈이 드러나면 미뤘던 가이드를 띄운다.
            if !isCovered { model.presentGuideIfFirstTime() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.sceneBecameActive() }
            } else if phase == .background {
                appModel.clearLibraryNotice()
            }
        }
    }

    private var guideButton: some View {
        Button {
            model.openGuide()
        } label: {
            Label(String(localized: .libraryGuide), systemImage: "questionmark.circle")
                .symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)
        }
    }

    private var settingsButton: some View {
        Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .failed, .notFound:
            LoadFailedState(title: String(localized: .libraryLoadFailedTitle)) { Task { await model.retry() } }
        case .loaded:
            sections
        }
    }

    private var sections: some View {
        // 히어로 바탕이 상태 막대 밑까지 깔리게 스크롤을 위 안전 영역 밖까지 펴고, 그만큼 히어로 안을 내린다.
        GeometryReader { proxy in
            homeScroll(topInset: proxy.safeAreaInsets.top)
                .ignoresSafeArea(.container, edges: .top)
        }
    }

    private func homeScroll(topInset: CGFloat) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                HomeHero(model: model, guideButton: guideButton, settingsButton: settingsButton)
                    .padding(.top, topInset)
                    .background(alignment: .bottom) {
                        UnevenRoundedRectangle(
                            bottomLeadingRadius: DSRadius.xl, bottomTrailingRadius: DSRadius.xl
                        )
                        .fill(model.heroTint)
                    }
                VStack(alignment: .leading, spacing: DSSpacing.s5) {
                    if let notice = appModel.libraryNotice {
                        Label(notice, systemImage: "info.circle")
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                    if let banner = model.offlineBanner {
                        Label(banner, systemImage: "wifi.slash")
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                    ForEach(model.sections, id: \.self) { section in
                        switch section {
                        case .pending: pendingSection
                        case .todayReview: todaySection
                        // 읽는 책은 위 히어로가, 다 읽은 책은 서재 탭이 보인다.
                        case .reading, .emptyLibrary, .finished: EmptyView()
                        case .recentHighlights: recentSection
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
                .padding(.top, DSSpacing.s5)
                .padding(.bottom, DSSpacing.s8)
            }
        }
        .refreshable { await model.refresh() }
        .scrollDismissesKeyboard(.interactively)
    }

    /// 칸 하나: 소제목과 흰 카드.
    private func homeCard(_ header: String?, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            if let header { DSSectionHeader(header) }
            VStack(alignment: .leading, spacing: 0) {
                content()
            }
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
        }
    }

    /// 오늘의 문장과 그 아래 해볼 것 한 줄. 카드 전체가 버튼 하나다(`TodaySentenceCard`, SEO-233).
    @ViewBuilder
    private var todaySection: some View {
        if let card = model.todayCard {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                if let title = LibraryModel.sectionHeader(.todayReview) { DSSectionHeader(title) }
                TodaySentenceCard(
                    text: card.text,
                    source: card.source,
                    accessibilityLabel: card.accessibilityLabel,
                    accessibilityHint: card.accessibilityHint
                ) {
                    model.openTodayReview()
                }
                todoRow
            }
        } else {
            todoRow
        }
    }

    /// 히어로 책의 해볼 것 하나. 누르면 해보기 상세.
    @ViewBuilder
    private var todoRow: some View {
        if let action = model.heroTodo {
            Button {
                model.openAction(id: action.id)
            } label: {
                HStack(spacing: DSSpacing.s3) {
                    Image(systemName: "circle")
                        .foregroundStyle(DSColor.inkTertiary)
                    Text(action.content)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.ink)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Spacer(minLength: DSSpacing.s2)
                    Text(.homeTodoBadge)
                        .dsTextStyle(.meta)
                        .fontWeight(.semibold)
                        .foregroundStyle(DSColor.brand)
                }
                .padding(.horizontal, DSSpacing.s4)
                .frame(maxWidth: .infinity, minHeight: DSSpacing.tapMin + DSSpacing.s4, alignment: .leading)
                .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                .dsCardShadow()
                .contentShape(.rect(cornerRadius: DSRadius.lg))
            }
            .dsPressable()
            .transition(DSTransition.fade)
        }
    }

    @ViewBuilder
    private var recentSection: some View {
        homeCard(LibraryModel.sectionHeader(.recentHighlights)) {
            ForEach(model.recentHighlights, id: \.id) { highlight in
                Button {
                    model.openRecentHighlight(id: highlight.id)
                } label: {
                    // 어느 책 몇 쪽인지(QA10-09). 옛 서버라 책 제목이 없으면 줄을 뺀다.
                    SentenceRow(text: highlight.text, source: LibraryModel.sourceText(highlight), lineLimit: 2)
                        .padding(DSSpacing.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(DSColor.ink)
                Divider().padding(.leading, DSSpacing.s4)
            }
            // 나머지는 내 문장 탭에서 본다. 같은 목록을 따로 두지 않고 탭을 바꾼다(SEO-256).
            Button {
                appModel.selectedTab = .highlights
            } label: {
                HStack(spacing: DSSpacing.s3) {
                    Text(.libraryRecentShowAll)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.ink)
                    Spacer(minLength: DSSpacing.s2)
                    DSChevron()
                }
                .padding(.horizontal, DSSpacing.s4)
                .frame(minHeight: DSSpacing.tapMin)
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var pendingSection: some View {
        if !model.visiblePending.isEmpty {
            homeCard(LibraryModel.sectionHeader(.pending)) {
                ForEach(model.visiblePending, id: \.sessionId) { item in
                    Button {
                        model.openPending(item)
                    } label: {
                        pendingRow(item)
                            .padding(DSSpacing.s4)
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, DSSpacing.s4)
                }
                // 목록 끝 펼침 줄. 편 뒤에는 "접기"(SEO-228).
                Group {
                    if let more = model.morePendingText {
                        DSDisclosureRow(more, isExpanded: false, copy: LibraryModel.disclosureCopy) {
                            model.expandPending()
                        }
                    } else if model.showsCollapsePending {
                        DSDisclosureRow(
                            String(localized: .libraryCollapse), isExpanded: true, copy: LibraryModel.disclosureCopy
                        ) {
                            model.collapsePending()
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
            }
        }
    }

    private func pendingRow(_ item: Library.Pending) -> some View {
        // 큰 글자에서는 배지를 아래로 내려 제목이 눌리지 않게 한다(QA3-02).
        let layout =
            dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: DSSpacing.s2))
            : AnyLayout(HStackLayout())
        return layout {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(model.titleText(for: item)).dsTextStyle(.itemTitle)
                Text(verbatim: "\(model.relativeText(for: item.endedAt)), \(item.bookTitle)")
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            StatusChip(model.chipText(for: item)).tone(model.chipTone(for: item))
        }
        .contentShape(Rectangle())
    }
}

/// 홈 맨 위 히어로. 읽고 있는 책의 큰 표지와 그 표지 색을 옅게 편 바탕, 제목, 모은 문장 수, "문장 찍기".
/// 읽는 책이 없으면 빈 표지 자리와 "책 고르기".
private struct HomeHero<Guide: View, Settings: View>: View {
    let model: LibraryModel
    let guideButton: Guide
    let settingsButton: Settings
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let book = model.heroBook
        let ink = book.map { BookCoverPalette.heroInk(at: $0.paletteIndex) } ?? DSColor.ink
        let inkSecondary = book.map { BookCoverPalette.heroInkSecondary(at: $0.paletteIndex) } ?? DSColor.inkSecondary
        VStack(spacing: DSSpacing.s4) {
            HStack(spacing: 0) {
                Text(.homeAppName)
                    .dsTextStyle(.tabTitle)
                    .foregroundStyle(ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: DSSpacing.s2)
                guideButton.labelStyle(.iconOnly).frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                settingsButton.labelStyle(.iconOnly).frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
            }
            .foregroundStyle(ink)
            .tint(ink)
            if let book {
                Button {
                    model.openBook(id: book.id)
                } label: {
                    BookCover(.xl, title: book.title, paletteIndex: book.paletteIndex)
                        .dsShadow(DSShadow.cover)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: .homeHeroCoverLabel(book.title)))
                .padding(.top, DSSpacing.s1)
                VStack(spacing: DSSpacing.s1) {
                    Text(book.title)
                        .dsTextStyle(.tabTitle)
                        .foregroundStyle(ink)
                        .multilineTextAlignment(.center)
                    if let stats = model.heroStatsText {
                        Text(stats)
                            .dsTextStyle(.body)
                            .foregroundStyle(inkSecondary)
                    }
                }
                startButton(title: String(localized: .homeHeroCapture), systemImage: "camera")
            } else if let card = model.firstBookCard {
                emptyCover(ink: inkSecondary)
                    .padding(.top, DSSpacing.s1)
                Text(card.title)
                    .dsTextStyle(.tabTitle)
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                startButton(title: String(localized: .homeHeroEmptyPick), systemImage: "book")
            }
            if let hint = model.startReadingHint {
                Text(hint)
                    .dsTextStyle(.note)
                    .foregroundStyle(inkSecondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.top, DSSpacing.s1)
        .padding(.bottom, DSSpacing.s6)
        .frame(maxWidth: .infinity)
        .dsAnimation(value: book)
    }

    /// 히어로의 주 동작. 독서 시작과 같은 곳으로 간다(책 고르기 시트, 책이 없으면 책 추가).
    private func startButton(title: String, systemImage: String) -> some View {
        Button {
            appModel.clearLibraryNotice()
            model.startReading()
        } label: {
            Label(title, systemImage: systemImage)
                .padding(.horizontal, DSSpacing.s3)
        }
        .dsPrimary(fullWidth: false, tint: DSColor.ink)
        .disabled(!model.canStartReading)
        .padding(.top, DSSpacing.s1)
    }

    /// 읽는 책이 없을 때 큰 표지 자리. 점선과 +.
    private func emptyCover(ink: Color) -> some View {
        RoundedRectangle(cornerRadius: DSRadius.md)
            .strokeBorder(ink, style: StrokeStyle(lineWidth: DSStroke.regular, dash: [6, 5]))
            .frame(width: BookCover.Size.xl.width, height: BookCover.Size.xl.height)
            .overlay {
                Image(systemName: "plus")
                    .dsTextStyle(.screenTitle)
                    .foregroundStyle(ink)
            }
            .accessibilityHidden(true)
    }
}
