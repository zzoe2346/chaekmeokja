import APIClient
import DesignSystem
import SwiftUI

/// 서재(S03). 모양은 `D-Merged`(분위기 시안 캔버스), `v2-Main`, `v2-LibraryEmpty`, `v2-Loading`, `v2-Offline`, `v2-LoadError` 보드.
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
                // 로딩과 실패에도 목록과 같은 회색 묶음 배경(QA2-18과 같은 까닭)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .libraryTitle))
                // 불러오는 중과 실패에도 큰 제목이 같은 자리에 있다(SEO-227).
                .tabTitle(String(localized: .libraryTitle))
                .safeAreaInset(edge: .bottom) { startReadingBar }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            model.openGuide()
                        } label: {
                            Label(String(localized: .libraryGuide), systemImage: "questionmark.circle")
                                .symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
                    }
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
            // 알림으로 연 복습 카드나 세션 화면이 닫혀 서재가 드러나면 미뤘던 가이드를 띄운다.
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
        List {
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
                case .reading, .emptyLibrary: readingSection
                case .recentHighlights: recentSection
                case .finished: finishedSection
                }
            }
        }
        .dsListBackground()
        .refreshable { await model.refresh() }
        // 첫 책 카드에서 제목을 적다가 키보드를 아래로 끌면 손가락을 따라 내려간다(LIB-08).
        // .immediately는 끌기 시작하자마자 한 번에 사라져 갑작스러웠다.
        .scrollDismissesKeyboard(.interactively)
    }

    /// 오늘의 문장. 카드 전체가 버튼 하나다(`TodaySentenceCard`, SEO-233). 제목은 카드 밖 소제목(SEO-252).
    @ViewBuilder
    private var todaySection: some View {
        if let card = model.todayCard {
            Section {
                TodaySentenceCard(
                    text: card.text,
                    source: card.source,
                    accessibilityLabel: card.accessibilityLabel,
                    accessibilityHint: card.accessibilityHint
                ) {
                    model.openTodayReview()
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } header: {
                if let title = LibraryModel.sectionHeader(.todayReview) { DSSectionHeader(title) }
            }
        }
    }

    @ViewBuilder
    private var recentSection: some View {
        Section {
            ForEach(model.recentHighlights, id: \.id) { highlight in
                Button {
                    model.openRecentHighlight(id: highlight.id)
                } label: {
                    // 어느 책 몇 쪽인지(QA10-09). 옛 서버라 책 제목이 없으면 줄을 뺀다.
                    SentenceRow(text: highlight.text, source: LibraryModel.sourceText(highlight), lineLimit: 2)
                }
                .foregroundStyle(DSColor.ink)
            }
            // 나머지는 내 문장 탭에서 본다. 서재 안에 같은 목록을 따로 두지 않고 탭을 바꾼다(SEO-256).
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
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
        } header: {
            if let title = LibraryModel.sectionHeader(.recentHighlights) { DSSectionHeader(title) }
        }
    }

    @ViewBuilder
    private var pendingSection: some View {
        if !model.visiblePending.isEmpty {
            Section {
                ForEach(model.visiblePending, id: \.sessionId) { item in
                    Button {
                        model.openPending(item)
                    } label: {
                        pendingRow(item)
                    }
                    .buttonStyle(.plain)
                }
                // 목록 끝 펼침 줄. 편 뒤에는 "접기"(SEO-228).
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
            } header: {
                if let title = LibraryModel.sectionHeader(.pending) { DSSectionHeader(title) }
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

    @ViewBuilder
    private var readingSection: some View {
        if model.isEmptyLibrary {
            if let card = model.firstBookCard {
                FirstBookSection(library: model, card: card)
            }
        } else {
            let isCarousel =
                LibraryModel.coverLayout(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize) == .carousel
            Section {
                switch LibraryModel.coverLayout(isAccessibilitySize: dynamicTypeSize.isAccessibilitySize) {
                case .carousel:
                    ScrollView(.horizontal, showsIndicators: false) {
                        LazyHStack(alignment: .top, spacing: DSSpacing.s3) {
                            ForEach(model.coverBooks) { book in
                                coverCell(book)
                            }
                        }
                        // 행이 화면 끝까지 넓어진 만큼 안쪽 여백을 늘려 제목 글자와 맞춘다.
                        .padding(.horizontal, DSSpacing.s8)
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                case .list:
                    ForEach(model.coverBooks) { book in
                        bookRow(id: book.id, title: book.title, highlightCount: book.highlightCount)
                    }
                    readingDisclosureRow
                }
            } header: {
                if let title = LibraryModel.sectionHeader(.reading) {
                    HStack(alignment: .center, spacing: DSSpacing.s2) {
                        DSSectionHeader(title)
                        // 책 추가는 소제목 오른쪽 + 하나(SEO-256). 툴바 아이콘과 같은 결: 테 없는 brand 아이콘.
                        Button {
                            model.addBookFromShelf()
                        } label: {
                            Image(systemName: "plus")
                                .dsTextStyle(.itemTitle)
                                .foregroundStyle(DSColor.brand)
                                .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: .libraryBookAddTitle))
                    }
                    // 섹션이 화면 너비로 펴져도 머리는 다른 섹션 머리와 같은 선에.
                    .padding(.horizontal, isCarousel ? DSSpacing.s4 : 0)
                }
            }
            // 표지 줄은 행 테두리가 아니라 화면 끝에서 잘리게 섹션을 화면 너비로 편다.
            .listSectionMargins(.horizontal, isCarousel ? 0 : nil)
            // 화면 너비로 편 표지 줄 섹션에는 줄을 둘 수 없어, 펼침 줄은 바로 아래 칸에 둔다.
            if isCarousel, model.allReadingBooksText != nil || model.showsAllReadingBooks {
                Section { readingDisclosureRow }
            }
        }
    }

    /// 읽는 책 목록 끝 펼침 줄. "N권 더 보기", 편 뒤에는 "접기"(QA13-09, SEO-228).
    @ViewBuilder
    private var readingDisclosureRow: some View {
        if let more = model.allReadingBooksText {
            DSDisclosureRow(more, isExpanded: false, copy: LibraryModel.disclosureCopy) {
                Task { await model.showAllReadingBooks() }
            }
        } else if model.showsAllReadingBooks {
            DSDisclosureRow(
                String(localized: .libraryCollapse), isExpanded: true, copy: LibraryModel.disclosureCopy
            ) {
                model.hideAllReadingBooks()
            }
        }
    }

    /// 색 표지와 "문장 N". 누르면 S15.
    private func coverCell(_ book: LibraryModel.CoverBook) -> some View {
        Button {
            model.openBook(id: book.id)
        } label: {
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                BookCover(title: book.title, paletteIndex: book.paletteIndex)
                Text(book.captionText)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var finishedSection: some View {
        if model.finishedBooksText != nil {
            Section {
                // 소제목 "다 읽은 책" 아래 펼침 줄 "N권 보기 ⌄", 편 뒤에는 "접기 ⌃"(SEO-252).
                // VoiceOver는 줄만 들어도 무엇을 펴는지 알게 칸 이름을 앞에 붙여 읽는다.
                DSDisclosureRow(
                    model.finishedToggleText,
                    isExpanded: model.isFinishedExpanded,
                    copy: LibraryModel.disclosureCopy,
                    accessibilityLabel: "\(model.finishedTitleText), \(model.finishedToggleText)"
                ) {
                    if model.isFinishedExpanded {
                        model.collapseFinishedBooks()
                    } else {
                        Task { await model.expandFinishedBooks() }
                    }
                }
                if model.isFinishedExpanded {
                    ForEach(model.finishedBooks, id: \.id) { book in
                        bookRow(id: book.id, title: book.title, highlightCount: book.highlightCount)
                            .onAppear {
                                if book.id == model.finishedBooks.last?.id {
                                    Task { await model.loadMoreFinishedBooks() }
                                }
                            }
                    }
                    // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표(SEO-231).
                    if model.isLoadingMoreFinished { DSLoadingMoreRow() }
                }
            } header: {
                if let title = LibraryModel.sectionHeader(.finished) { DSSectionHeader(title) }
            }
        }
    }

    /// 책 줄: 작은 표지, 제목과 문장 수, 꺾쇠. 누르면 S15.
    private func bookRow(id: String, title: String, highlightCount: Int) -> some View {
        Button {
            model.openBook(id: id)
        } label: {
            HStack(spacing: DSSpacing.s3) {
                BookCover(.s, title: title, paletteIndex: BookCoverPalette.index(for: id))
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(title).dsTextStyle(.itemTitle)
                    Text(.libraryHighlightCount(highlightCount))
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(DSColor.inkTertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var startReadingBar: some View {
        VStack(spacing: DSSpacing.s2) {
            if let hint = model.startReadingHint {
                Text(hint)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            // 본문 위에 떠 있는 주 동작이라 강조색 유리 버튼(화면당 하나, `Start-Button` A안).
            // 첫 책 카드가 보이면 카드의 제목으로 넣고 시작한다(LIB-08). 버튼은 하나만 둔다.
            Button {
                appModel.clearLibraryNotice()
                Task { await model.tapStartButton() }
            } label: {
                // 첫 책을 넣고 시작하는 동안 글자 옆에 작은 돌림표(SEO-231).
                Label {
                    DSBusyLabel(model.startButtonTitle, isBusy: model.isStartButtonBusy)
                } icon: {
                    Image(systemName: "book.fill")
                }
                .padding(.horizontal, DSSpacing.s2)
            }
            .dsGlass(prominent: true)
            // 가장 큰 글자에서 떠 있는 버튼이 본문을 많이 가리지 않게 상한을 둔다(QA4-06).
            .dynamicTypeSize(...DynamicTypeSize.accessibility1)
            .disabled(!model.canTapStartButton)
        }
        .padding(DSSpacing.s4)
    }
}

/// 읽는 책이 없는 서재의 첫 책 카드(LIB-08, `v2-LibraryEmpty` D안). 제목을 적고 떠 있는 버튼이나 이동 키를 누르면
/// 책을 넣고 곧바로 독서를 시작한다. 시작 버튼은 떠 있는 것 하나라 이 카드에는 두지 않는다.
private struct FirstBookSection: View {
    let library: LibraryModel
    let card: LibraryModel.FirstBookCard
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        @Bindable var book = library.firstBook
        Section {
            VStack(spacing: DSSpacing.s4) {
                HStack(spacing: DSSpacing.s3) {
                    if card.kind == .next {
                        finishedSlot
                    } else {
                        emptySlot
                    }
                    addSlot
                    emptySlot
                }
                .accessibilityHidden(true)
                .padding(.bottom, DSSpacing.s1)
                VStack(spacing: DSSpacing.s2) {
                    Text(card.title)
                        .dsTextStyle(.screenTitle)
                        .foregroundStyle(DSColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(card.message)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    TextField(String(localized: .libraryAddTitlePlaceholder), text: $book.title)
                        // 책 제목은 사전에 없는 낱말이 많다(QA13-12와 같은 까닭).
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .focused($isTitleFocused)
                        .onSubmit { Task { await library.tapStartButton() } }
                        .padding(.horizontal, DSSpacing.s3)
                        .frame(minHeight: DSSpacing.tapMin)
                        .background(DSColor.surfaceSunken, in: .rect(cornerRadius: DSRadius.md))
                    if let message = book.message {
                        Text(message)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.warning)
                    }
                    if book.showsStartDuplicate {
                        // 본문 동작은 캡슐. 같은 책이면 아래 시작 버튼이 꺼져 이 칸의 꽉 찬 캡슐 하나가 주 동작이다(SEO-228).
                        // 기본 모양이 아닌 버튼이라 List 행 전체로 탭을 받지 않고 제 자리의 탭을 먼저 받는다.
                        Button(String(localized: .libraryStartDuplicate), systemImage: "book") {
                            Task { await book.startDuplicate() }
                        }
                        .dsCapsule(.filled)
                    }
                }
            }
            .padding(.vertical, DSSpacing.s4)
            // 제목 칸 밖을 누르면 키보드를 내린다. 제목 칸을 누르는 것은 칸이 먼저 받는다.
            .contentShape(Rectangle())
            .onTapGesture { isTitleFocused = false }
        }
    }

    private static let slotSize = CGSize(width: 56, height: 82)

    private var emptySlot: some View {
        RoundedRectangle(cornerRadius: DSRadius.sm)
            .strokeBorder(DSColor.separator, style: StrokeStyle(lineWidth: DSStroke.regular, dash: [5, 4]))
            .frame(width: Self.slotSize.width, height: Self.slotSize.height)
    }

    /// 가운데 칸. 강조색 점선과 +.
    private var addSlot: some View {
        RoundedRectangle(cornerRadius: DSRadius.sm)
            .strokeBorder(DSColor.brand, style: StrokeStyle(lineWidth: DSStroke.regular, dash: [5, 4]))
            .frame(width: Self.slotSize.width, height: Self.slotSize.height)
            .overlay {
                Image(systemName: "plus")
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.brand)
            }
    }

    /// 다 읽은 책이 있을 때 왼쪽 칸. 채운 면과 체크(점선 없음).
    private var finishedSlot: some View {
        RoundedRectangle(cornerRadius: DSRadius.sm)
            .fill(DSColor.surfaceSunken)
            .frame(width: Self.slotSize.width, height: Self.slotSize.height)
            .overlay {
                Image(systemName: "checkmark")
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.inkSecondary)
            }
    }
}
