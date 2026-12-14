import APIClient
import DesignSystem
import SwiftUI

/// 홈 탭(S03). 오늘 할 것을 모은다: 읽고 있는 책 히어로, 이어서 하기, 오늘의 문장, 최근 문장.
/// 모양은 홈 시안(`Main.dc.html`, 디자인 캔버스 9rXWWy9EK9QjZocTCqJcqz). 책을 보는 곳은 서재 탭(`ShelfView`)이다.
/// 화면 모델은 서재 시절부터 쓰던 `LibraryModel`이다(`GET /library`).
struct LibraryView: View {
    @State private var model: LibraryModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(AppModel.self) private var appModel
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Namespace private var bookZoom

    init(model: LibraryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 같은 화면 안 단계다.
                .dsPhaseTransition(model.phase)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                // 쌓인 화면의 뒤로 가기 이름. 윗줄은 다른 탭처럼 고정이고 왼쪽에 앱 이름(900)을 둔다.
                .navigationTitle(String(localized: .mainTabHome))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        AppWordmark(String(localized: .homeAppName))
                    }
                    .sharedBackgroundVisibility(.hidden)
                    ToolbarItem(placement: .topBarTrailing) { settingsButton }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path, onBookChanged: { model.bookDidChange() })
        .environment(\.bookZoomNamespace, bookZoom)
        .sheet(isPresented: $model.isBookPickerPresented, onDismiss: { model.bookPickerDidDismiss() }) {
            if let bookPicker = model.bookPicker {
                BookPickerSheet(model: bookPicker)
            }
        }
        .sheet(isPresented: $model.isBookAddPresented, onDismiss: { model.bookAddDidDismiss() }) {
            if let bookAdd = model.bookAdd {
                BookAddView(model: bookAdd)
            }
        }
        .task { await model.onAppear() }
        .task { await appModel.drawer.load() }
        .task { appModel.refreshTryCard() }
        // 책 상세에서 바꾸고 돌아오면(`bookDidChange`) 다시 부른다. 바뀐 것이 없으면 `onAppear`가 그냥 끝난다.
        .onChange(of: model.path.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.onAppear() } }
        }
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed {
                Task { await model.sessionDidClose() }
                Task { await appModel.drawer.load() }
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await model.sceneBecameActive() }
            } else if phase == .background {
                appModel.clearLibraryNotice()
            }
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
            LoadFailedState(title: String(localized: .homeLoadFailedTitle)) { Task { await model.retry() } }
        case .loaded:
            sections
        }
    }

    /// 히어로 바탕. 보이는 책의 색 면이고, 책이 없으면 `surfaceSunken`.
    @ViewBuilder
    private var heroSurface: some View {
        if let index = model.heroPaletteIndex {
            BookCoverPalette.heroBackground(at: index)
        } else {
            model.heroTint
        }
    }

    private var sections: some View {
        ScrollView {
            VStack(spacing: 0) {
                // 히어로는 표지 색을 옅게 편 둥근 카드. 다른 탭처럼 고정 윗줄 아래에서 스크롤된다.
                HomeHero(model: model)
                    .background {
                        heroSurface.clipShape(.rect(cornerRadius: DSRadius.xl))
                    }
                    // 책을 넘기면 바탕 색도 내용과 함께 바뀐다.
                    .dsAnimation(value: model.heroBook?.id)
                    .padding(.horizontal, DSSpacing.s4)
                    .padding(.top, DSSpacing.s2)
                VStack(alignment: .leading, spacing: DSSpacing.s5) {
                    if model.showsAddMyBook(sampleBookId: appModel.onboardingStore.sampleBookId) {
                        // 체험 카드를 닫기 전에는 "내 책 추가하기"와 "문장 고르기 체험"을 반쪽씩 나란히 둔다.
                        if appModel.showsTryCard {
                            // 큰 글자에서는 반쪽이 너무 좁아 위아래로 쌓는다.
                            let halves =
                                dynamicTypeSize.isAccessibilitySize
                                ? AnyLayout(VStackLayout(spacing: DSSpacing.s3))
                                : AnyLayout(HStackLayout(alignment: .top, spacing: DSSpacing.s3))
                            halves {
                                halfCard(
                                    icon: "plus", title: String(localized: .libraryAddMyBook),
                                    body: String(localized: .libraryAddMyBookShort),
                                    onCoral: true
                                ) {
                                    appModel.clearLibraryNotice()
                                    model.addMyBook()
                                }
                                .disabled(!model.canStartReading)
                                halfCard(
                                    icon: "hand.tap", title: String(localized: .libraryTryCardTitle),
                                    body: String(localized: .libraryTryCardBody),
                                    onCoral: false
                                ) {
                                    appModel.openSamplePractice()
                                }
                                .overlay(alignment: .topTrailing) {
                                    Button {
                                        DSMotion.perform { appModel.dismissTryCard() }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .dsTextStyle(.note)
                                            .foregroundStyle(DSColor.inkSecondary)
                                            .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                                            .contentShape(.rect)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel(String(localized: .libraryTryCardDismiss))
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .transition(DSTransition.fade)
                        } else {
                            addMyBookCard
                                .transition(DSTransition.fade)
                        }
                    }
                    // 서랍에 묶음이 있으면 홈 맨 위 카드로 쌓인 종이를 보인다.
                    if !appModel.drawer.items.isEmpty {
                        DrawerPile(model: appModel.drawer)
                            .transition(DSTransition.fade)
                    }
                    if let banner = model.offlineBanner {
                        Label(banner, systemImage: "wifi.slash")
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                            .transition(DSTransition.fade)
                    }
                    ForEach(model.sections, id: \.self) { section in
                        switch section {
                        case .pending: pendingSection
                        case .todayReview: todaySection
                        // 읽는 책은 위 히어로가, 다 읽은 책은 서재 탭이 보인다.
                        case .recentHighlights: recentSection
                        }
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
                .padding(.top, DSSpacing.s5)
                .padding(.bottom, DSSpacing.s8)
                // 연결 안내 줄이 생기거나 사라질 때 흐려지며 바뀐다.
                .dsAnimation(value: model.offlineBanner)
            }
        }
        .refreshable {
            async let drawer: Void = appModel.drawer.load()
            await model.refresh()
            await drawer
        }
        .scrollDismissesKeyboard(.interactively)
    }

    /// 칸 하나: 흰 카드. 소제목은 카드 안 맨 위에 둔다.
    private func homeCard(_ header: String?, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if let header {
                DSCardTitle(header)
                    .padding(.horizontal, DSSpacing.s4)
                    .padding(.top, DSSpacing.s4)
            }
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    /// 홈 반쪽 카드. 아이콘, 제목, 한 줄 설명을 세로로 둔다.
    private func halfCard(
        icon: String, title: String, body: String, onCoral: Bool, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Image(systemName: icon)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(onCoral ? DSHighlightSurface.coral : DSColor.onBrand)
                    .frame(width: DSSpacing.s8 + DSSpacing.s1, height: DSSpacing.s8 + DSSpacing.s1)
                    .background(onCoral ? DSColor.onBrand : DSColor.brand, in: .rect(cornerRadius: DSRadius.md))
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(onCoral ? DSColor.onBrand : DSColor.ink)
                Text(verbatim: body)
                    .dsTextStyle(.note)
                    .foregroundStyle(onCoral ? DSColor.onBrand.opacity(0.85) : DSColor.inkSecondary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(onCoral ? DSHighlightSurface.coral : DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dsPressable()
        .dsCardShadow()
    }

    /// 예시 책만 있을 때 "내 책 추가하기" 카드. 누르면 책 추가 화면이 바로 뜬다.
    private var addMyBookCard: some View {
        Button {
            appModel.clearLibraryNotice()
            model.addMyBook()
        } label: {
            HStack(spacing: DSSpacing.s3) {
                Image(systemName: "plus")
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSHighlightSurface.coral)
                    .frame(width: DSSpacing.s8 + DSSpacing.s1, height: DSSpacing.s8 + DSSpacing.s1)
                    .background(DSColor.onBrand, in: .rect(cornerRadius: DSRadius.md))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(.libraryAddMyBook)
                        .dsTextStyle(.sectionTitle)
                        .foregroundStyle(DSColor.onBrand)
                    Text(.libraryAddMyBookBody)
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.onBrand.opacity(0.85))
                        .multilineTextAlignment(.leading)
                }
                Spacer(minLength: DSSpacing.s2)
                DSChevron(color: .onBrand)
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            // 예시 책 다음 할 일이라 홈에서 가장 눈에 띄게, 초록 버튼과 겹치지 않는 코랄 면.
            .background(DSHighlightSurface.coral, in: .rect(cornerRadius: DSRadius.lg))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .dsPressable()
        .dsCardShadow()
        .disabled(!model.canStartReading)
    }

    /// 오늘의 문장. 카드 전체가 버튼 하나이고 제목은 카드 안에 둔다(`TodaySentenceCard`).
    /// 흰 면에 쇼츠 장과 같은 부품(울림, 한 줄 감상, 표지와 출처 줄). 책 색은 작은 표지에만 둔다.
    @ViewBuilder
    private var todaySection: some View {
        if let card = model.todayCard {
            TodaySentenceCard(
                title: card.title,
                text: card.text,
                source: card.source,
                dateText: card.dateText,
                book: card.book,
                feeling: card.feeling,
                note: card.note,
                accessibilityLabel: card.accessibilityLabel,
                accessibilityHint: card.accessibilityHint
            ) {
                model.openTodayReview()
            }
            // 상세를 받아 울림·감상이 붙으면 카드가 부드럽게 늘어난다.
            .dsAnimation(value: card)
            .task(id: card.text) { await model.loadTodayDetail() }
        }
    }

    @ViewBuilder
    private var recentSection: some View {
        homeCard(LibraryModel.sectionHeader(.recentHighlights)) {
            ForEach(model.recentHighlights, id: \.id) { highlight in
                Button {
                    model.openRecentHighlight(id: highlight.id)
                } label: {
                    // 어느 책 몇 쪽인지. 옛 서버라 책 제목이 없으면 줄을 뺀다.
                    SentenceRow(text: highlight.text, source: LibraryModel.sourceText(highlight), lineLimit: 2)
                        .padding(DSSpacing.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(DSColor.ink)
                Divider().padding(.leading, DSSpacing.s4)
            }
            // 나머지는 내 문장 탭에서 본다. 같은 목록을 따로 두지 않고 탭을 바꾼다.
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
                // 목록 끝 펼침 줄. 편 뒤에는 "접기".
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
        // 큰 글자에서는 배지를 아래로 내려 제목이 눌리지 않게 한다.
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

/// 홈 맨 위 히어로. 읽고 있는 책의 큰 표지와 그 표지 색을 옅게 편 바탕, 제목, 모은 문장 수, "이 책으로 독서 시작".
/// 읽는 책이 없으면 빈 표지 자리와 "책 고르기".
private struct HomeHero: View {
    let model: LibraryModel
    @Environment(AppModel.self) private var appModel

    var body: some View {
        let book = model.heroBook
        let ink = book.map { BookCoverPalette.heroInk(at: $0.paletteIndex) } ?? DSColor.ink
        let inkSecondary = book.map { BookCoverPalette.heroInkSecondary(at: $0.paletteIndex) } ?? DSColor.inkSecondary
        VStack(spacing: DSSpacing.s4) {
            if book != nil {
                pager
                if model.heroBooks.count > 1 {
                    dots(ink: ink)
                }
                startHeroButton
                    .tipAnchor(.homeStart)
            } else if let card = model.firstBookCard {
                emptyCover(ink: inkSecondary)
                    .padding(.top, DSSpacing.s1)
                Text(card.title)
                    .dsTextStyle(.coverTitle)
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DSSpacing.s5)
                Button {
                    appModel.clearLibraryNotice()
                    model.startReading()
                } label: {
                    Label(String(localized: .homeHeroEmptyPick), systemImage: "book")
                        .padding(.horizontal, DSSpacing.s3)
                }
                .dsPrimary(fullWidth: false)
                .disabled(!model.canStartReading)
                .tipAnchor(.homeStart)
                .padding(.top, DSSpacing.s1)
            }
            if let hint = model.startReadingHint {
                Text(hint)
                    .dsTextStyle(.note)
                    .foregroundStyle(inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, DSSpacing.s5)
            }
        }
        .padding(.vertical, DSSpacing.s6)
        .frame(maxWidth: .infinity)
        .dsAnimation(value: book)
    }

    /// "이 책으로 독서 시작"
    private var startHeroButton: some View {
        Button {
            appModel.clearLibraryNotice()
            Task { await model.startHeroBook() }
        } label: {
            Label {
                Text(.libraryStartDuplicate)
            } icon: {
                // 기다리는 동안 책 아이콘 자리에 돌림표. 버튼 너비와 글자 자리가 그대로다.
                DSBusyIcon(systemName: "book.fill", isBusy: model.isStartingHeroBook, spinnerTint: DSColor.onBrand)
            }
            .padding(.horizontal, DSSpacing.s3)
        }
        .dsPrimary(fullWidth: false)
        .disabled(!model.canStartReading || model.isStartingHeroBook)
    }

    /// 읽는 책을 한 장씩 옆으로 넘기는 칸. 넘기면 보이는 책이 바뀌고 바탕 색과 버튼이 그 책을 따른다.
    private var pager: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 0) {
                ForEach(model.heroBooks) { book in
                    page(book)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .scrollPosition(id: Binding(get: { model.heroBook?.id }, set: { model.selectHeroBook(id: $0) }))
    }

    /// 히어로 한 장: 큰 표지(누르면 책 상세), 제목, 모은 문장 수.
    private func page(_ book: LibraryModel.HeroBook) -> some View {
        VStack(spacing: DSSpacing.s4) {
            Button {
                model.openBook(id: book.id)
            } label: {
                BookCover(.xl, title: book.title, paletteIndex: book.paletteIndex, imageURL: book.coverUrl)
                    .bookZoomSource(id: book.id)
                    .dsShadow(DSShadow.cover)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(String(localized: .homeHeroCoverLabel(book.title)))
            .padding(.top, DSSpacing.s1)
            VStack(spacing: DSSpacing.s1) {
                Text(book.title)
                    .dsTextStyle(.coverTitle)
                    .foregroundStyle(BookCoverPalette.heroInk(at: book.paletteIndex))
                    .multilineTextAlignment(.center)
                Text(book.statsText)
                    .dsTextStyle(.body)
                    .foregroundStyle(BookCoverPalette.heroInkSecondary(at: book.paletteIndex))
            }
        }
        .padding(.horizontal, DSSpacing.s5)
        .frame(maxWidth: .infinity)
    }

    /// 몇 번째 책인지 점. 보이는 책은 진한 점.
    private func dots(ink: Color) -> some View {
        HStack(spacing: DSSpacing.s2) {
            ForEach(model.heroBooks) { book in
                Circle()
                    .fill(book.id == model.heroBook?.id ? ink : DSColor.controlOff)
                    .frame(width: DSStepIndicator.dotSize, height: DSStepIndicator.dotSize)
            }
        }
        .accessibilityHidden(true)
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
