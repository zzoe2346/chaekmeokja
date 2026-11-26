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
                // 로딩과 실패에도 목록과 같은 회색 묶음 배경(QA2-18과 같은 까닭)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .libraryTitle))
                .safeAreaInset(edge: .bottom) { startReadingBar }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            model.openGuide()
                        } label: {
                            Label("가이드", systemImage: "questionmark.circle")
                                .symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)
                        }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("설정", systemImage: "gearshape") { model.openSettings() }
                    }
                }
                #if DEBUG
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            NavigationLink("컴포넌트 보기") { ComponentGallery() }
                        }
                    }
                #endif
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
        .sheet(isPresented: $model.isBookAddPresented) {
            if let bookAdd = model.bookAdd {
                BookAddView(model: bookAdd)
            }
        }
        .task { await model.onAppear() }
        // 책 상세에서 바꾸고 돌아오면(`bookDidChange`) 다시 부른다. 바뀐 것이 없으면 `onAppear`가 그냥 끝난다.
        .onChange(of: model.path.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.onAppear() } }
        }
        // 문장이 바뀌면 최근 문장, 오늘의 문장, 책별 문장 수를 다시 받는다.
        // 책 바뀜은 서재 스택의 책 상세가 `bookChanged`로 따로 알리고, 해보기는 서재에 보이지 않는다.
        .onDataChange { change in
            guard case .highlight(let change) = change else { return }
            Task { await model.apply(change) }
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
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed, .notFound:
            ContentUnavailableView {
                Label(String(localized: .libraryLoadFailedTitle), systemImage: "exclamationmark.triangle")
            } description: {
                Text(.libraryLoadFailedMessage)
            } actions: {
                Button(String(localized: .libraryRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loaded:
            sections
        }
    }

    private var sections: some View {
        List {
            if let notice = appModel.libraryNotice {
                Label(notice, systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            if let banner = model.offlineBanner {
                Label(banner, systemImage: "wifi.slash")
                    .font(.footnote)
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
        .refreshable { await model.refresh() }
        // 첫 책 카드에서 제목을 적다가 키보드를 아래로 끌면 손가락을 따라 내려간다(LIB-08).
        // .immediately는 끌기 시작하자마자 한 번에 사라져 갑작스러웠다.
        .scrollDismissesKeyboard(.interactively)
        .tabObject(title: String(localized: .libraryTitle)) { BookStackObject() }
    }

    /// 오늘의 문장. 카드 전체가 버튼 하나다(모양은 `D-Merged` 보드).
    @ViewBuilder
    private var todaySection: some View {
        if let card = model.todayCard {
            Section {
                Button {
                    model.openTodayReview()
                } label: {
                    VStack(alignment: .leading, spacing: DSSpacing.s3) {
                        Text(card.title)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.brand)
                        Text(card.quotedText)
                            .sentenceStyle(SentenceLength.tier(card.quotedText).style)
                            .foregroundStyle(DSColor.ink)
                            .multilineTextAlignment(.leading)
                            .lineLimit(
                                SentenceLength.lineLimit(
                                    placement: .library,
                                    tier: SentenceLength.tier(card.quotedText),
                                    isAccessibilitySize: dynamicTypeSize.isAccessibilitySize
                                )
                            )
                        HStack {
                            Text(card.source)
                            Spacer(minLength: DSSpacing.s2)
                            Image(systemName: "chevron.right")
                        }
                        .font(.footnote)
                        .foregroundStyle(DSColor.brand)
                    }
                    .padding(DSSpacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(card.accessibilityLabel)
                .accessibilityHint(card.accessibilityHint)
                .accessibilityAddTraits(.isButton)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
    }

    @ViewBuilder
    private var recentSection: some View {
        Section(String(localized: .libraryRecentHeader)) {
            ForEach(model.recentHighlights, id: \.id) { highlight in
                Button {
                    model.openRecentHighlight(id: highlight.id)
                } label: {
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        Text(highlight.text)
                            .sentenceStyle(.sentenceMuted)
                            .lineLimit(2)
                        // 어느 책 몇 쪽인지(QA10-09). 옛 서버라 책 제목이 없으면 줄을 뺀다.
                        if let source = LibraryModel.sourceText(highlight) {
                            Text(source)
                                .font(.caption)
                                .foregroundStyle(DSColor.inkTertiary)
                        }
                    }
                }
                .foregroundStyle(DSColor.ink)
            }
        }
    }

    @ViewBuilder
    private var pendingSection: some View {
        if !model.visiblePending.isEmpty {
            Section(String(localized: .libraryPendingContinue)) {
                ForEach(model.visiblePending, id: \.sessionId) { item in
                    Button {
                        model.openPending(item)
                    } label: {
                        pendingRow(item)
                    }
                    .buttonStyle(.plain)
                }
                if let more = model.morePendingText {
                    Button(more) { model.expandPending() }
                }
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
                Text(model.titleText(for: item)).font(.headline)
                Text(verbatim: "\(model.relativeText(for: item.endedAt)), \(item.bookTitle)")
                    .font(.subheadline)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer() }
            StatusChip(model.chipText(for: item))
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
                }
            } header: {
                HStack {
                    Text(.libraryReadingHeader)
                    Spacer()
                    // 그 자리 목록 펼침은 "N권 더 보기", 편 뒤에는 "접기"(QA13-09).
                    if let more = model.allReadingBooksText {
                        Button(more) { Task { await model.showAllReadingBooks() } }
                            .font(.subheadline)
                            .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
                            .contentShape(Rectangle())
                    } else if model.showsAllReadingBooks {
                        Button("접기") { model.hideAllReadingBooks() }
                            .font(.subheadline)
                            .frame(minWidth: DSSpacing.tapMin, minHeight: DSSpacing.tapMin)
                            .contentShape(Rectangle())
                    }
                }
                // 섹션이 화면 너비로 펴져도 머리는 다른 섹션 머리와 같은 선에.
                .padding(.horizontal, isCarousel ? DSSpacing.s4 : 0)
            }
            // 표지 줄은 행 테두리가 아니라 화면 끝에서 잘리게 섹션을 화면 너비로 편다.
            .listSectionMargins(.horizontal, isCarousel ? 0 : nil)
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
                    .font(.caption)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var finishedSection: some View {
        if let finished = model.finishedBooksText {
            Section {
                // 해본 것(S14), 책 고르기와 같은 머리: 오른쪽 화살표 하나, 접힘 ⌄ 펼침 ⌃(QA13-09).
                Button {
                    if model.isFinishedExpanded {
                        model.collapseFinishedBooks()
                    } else {
                        Task { await model.expandFinishedBooks() }
                    }
                } label: {
                    HStack {
                        Text(finished)
                            .foregroundStyle(DSColor.ink)
                        Spacer()
                        Image(systemName: model.isFinishedExpanded ? "chevron.up" : "chevron.down")
                            .foregroundStyle(DSColor.inkSecondary)
                            .accessibilityHidden(true)
                    }
                    .frame(minHeight: DSSpacing.tapMin)
                    .contentShape(Rectangle())
                }
                .accessibilityValue(
                    model.isFinishedExpanded
                        ? String(localized: .libraryExpanded) : String(localized: .libraryCollapsed))
                if model.isFinishedExpanded {
                    ForEach(model.finishedBooks, id: \.id) { book in
                        bookRow(id: book.id, title: book.title, highlightCount: book.highlightCount)
                            .onAppear {
                                if book.id == model.finishedBooks.last?.id {
                                    Task { await model.loadMoreFinishedBooks() }
                                }
                            }
                    }
                }
            }
        }
    }

    /// 누르면 S15.
    private func bookRow(id: String, title: String, highlightCount: Int) -> some View {
        Button {
            model.openBook(id: id)
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(title).font(.headline)
                    Text(.libraryHighlightCount(highlightCount))
                        .font(.subheadline)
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
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            // 본문 위에 떠 있는 주 동작이라 강조색 유리 버튼(화면당 하나, `Start-Button` A안).
            // 첫 책 카드가 보이면 카드의 제목으로 넣고 시작한다(LIB-08). 버튼은 하나만 둔다.
            Button {
                appModel.clearLibraryNotice()
                Task { await model.tapStartButton() }
            } label: {
                Label(model.startButtonTitle, systemImage: "book.fill")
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
                        .font(.title3.weight(.bold))
                        .foregroundStyle(DSColor.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(card.message)
                        .font(.subheadline)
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
                            .font(.footnote)
                            .foregroundStyle(DSColor.warning)
                    }
                    if book.showsStartDuplicate {
                        Button("그 책으로 독서 시작") { Task { await book.startDuplicate() } }
                            .font(.footnote.weight(.semibold))
                            // List 행 안의 기본 버튼은 행 전체로 탭을 받아, 카드 행의 키보드 내리기 탭에 먹힌다.
                            // borderless면 버튼이 제 자리의 탭을 먼저 받는다.
                            .buttonStyle(.borderless)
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
            .strokeBorder(DSColor.separator, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .frame(width: Self.slotSize.width, height: Self.slotSize.height)
    }

    /// 가운데 칸. 강조색 점선과 +.
    private var addSlot: some View {
        RoundedRectangle(cornerRadius: DSRadius.sm)
            .strokeBorder(DSColor.brand, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            .frame(width: Self.slotSize.width, height: Self.slotSize.height)
            .overlay {
                Image(systemName: "plus")
                    .font(.title3.weight(.semibold))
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
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(DSColor.inkSecondary)
            }
    }
}
