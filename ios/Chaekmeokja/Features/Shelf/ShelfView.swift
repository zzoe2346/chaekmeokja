import APIClient
import DesignSystem
import SwiftUI

/// 서재 탭. "읽는 중 / 다 읽음" 캡슐 거르기와 3열 표지 책장. 줄마다 나무색 선반 막대(`BookShelfPlank`)를 깔고
/// 표지 아래 "문장 N"을 둔다. 표지를 누르면 책 상세(S15). 모양은 서재 시안(`Library.dc.html`).
struct ShelfView: View {
    @State private var model: ShelfModel
    @Environment(AppModel.self) private var appModel

    init(model: ShelfModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                .dsPhaseTransition(model.phase)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
                .navigationTitle(String(localized: .libraryTitle))
                .tabTitle(String(localized: .libraryTitle))
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(String(localized: .shelfAddBook), systemImage: "plus") { model.addBook() }
                    }
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
                    }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path, onBookChanged: { Task { await model.refresh() } })
        .sheet(isPresented: $model.isBookAddPresented) {
            if let bookAdd = model.bookAdd {
                BookAddView(model: bookAdd)
            }
        }
        .task { await model.onAppear() }
        // 서재 첫 방문 안내의 "책 더하기".
        .onChange(of: appModel.tabTips.shelfAddRequested) { _, requested in
            guard requested else { return }
            appModel.tabTips.shelfAddRequested = false
            model.addBook()
        }
        .onChange(of: model.path.isEmpty) { _, isEmpty in
            if isEmpty { Task { await model.refresh() } }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .failed, .notFound:
            LoadFailedState(title: String(localized: .libraryLoadFailedTitle)) { Task { await model.refresh() } }
        case .loaded:
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s5) {
                    filters
                    if let empty = model.emptyCopy {
                        emptyShelf(empty)
                    } else {
                        shelves
                    }
                }
                .padding(.horizontal, DSSpacing.s5)
                .padding(.top, DSSpacing.s2)
                .padding(.bottom, DSSpacing.s8)
            }
            .refreshable { await model.refresh() }
        }
    }

    private var filters: some View {
        HStack(spacing: DSSpacing.s2) {
            ForEach(ShelfModel.Filter.allCases, id: \.self) { filter in
                let isOn = model.filter == filter
                Button {
                    model.select(filter)
                } label: {
                    Text(model.filterTitle(filter))
                        .dsTextStyle(.body)
                        .fontWeight(.semibold)
                        .foregroundStyle(isOn ? DSColor.bg : DSColor.ink)
                        .padding(.horizontal, DSSpacing.s4)
                        .frame(minHeight: DSSize.capsuleHeight)
                        .background(isOn ? DSColor.ink : DSColor.surface, in: .capsule)
                        .frame(minHeight: DSSpacing.tapMin)
                        .contentShape(.capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: .shelfFilterLabel))
    }

    private var shelves: some View {
        VStack(spacing: DSSpacing.s6) {
            ForEach(Array(model.shelves.enumerated()), id: \.offset) { offset, row in
                shelfRow(row, isFirst: offset == 0)
            }
        }
        .transition(DSTransition.fade)
        .id(model.filter)
    }

    /// 선반 한 줄: 표지(아래 맞춤), 선반 막대, 문장 수.
    private func shelfRow(_ books: [Book], isFirst: Bool) -> some View {
        VStack(spacing: DSSpacing.s2) {
            VStack(spacing: 0) {
                grid(books) { book in
                    BookCover(
                        title: book.title, paletteIndex: BookCoverPalette.index(for: book.id), imageURL: book.coverUrl
                    )
                    .dsShadow(DSShadow.shelfBook)
                    // 서재 첫 방문 안내가 첫 책을 비춘다.
                    .tipAnchor(.shelfBook, enabled: isFirst && book.id == books.first?.id)
                }
                .padding(.horizontal, DSSpacing.s2)
                BookShelfPlank()
            }
            grid(books) { book in
                Text(.shelfCaption(book.highlightCount))
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkSecondary)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DSSpacing.s2)
        }
    }

    /// 3칸 줄. 모자란 칸은 비워 두어 표지가 늘 같은 자리에 선다. 칸마다 누르면 책 상세.
    private func grid(_ books: [Book], @ViewBuilder cell: @escaping (Book) -> some View) -> some View {
        HStack(alignment: .bottom, spacing: DSSpacing.s4) {
            ForEach(0..<ShelfModel.booksPerShelf, id: \.self) { index in
                if index < books.count {
                    let book = books[index]
                    Button {
                        model.openBook(id: book.id)
                    } label: {
                        cell(book).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: .shelfBookLabel(book.title, book.highlightCount)))
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                }
            }
        }
    }

    /// 빈 책장. 선반 막대 하나와 안내, 읽는 중이면 홈으로 가는 캡슐.
    private func emptyShelf(_ copy: ShelfModel.EmptyCopy) -> some View {
        VStack(spacing: DSSpacing.s4) {
            BookShelfPlank()
                .padding(.top, BookCover.Size.l.height)
            VStack(spacing: DSSpacing.s2) {
                Text(copy.title)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                Text(copy.message)
                    .dsTextStyle(.body)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .multilineTextAlignment(.center)
            if model.filter == .reading {
                Button(String(localized: .shelfEmptyGoHome), systemImage: "house") {
                    appModel.selectedTab = .home
                }
                .dsCapsule()
            }
        }
        .frame(maxWidth: .infinity)
        .transition(DSTransition.fade)
    }
}
