import APIClient
import DesignSystem
import SwiftUI

/// 내 문장(S12). 모양은 `v2-MySentences`, `v2-MySentencesA`, `v2-MySentencesEmpty`, `v2-LoadError` 보드.
///
/// 다른 폴더가 `MySentencesView(bookId:)`로 한 책으로 거른 채 연다. 문장 탭은 nil로 연다.
/// 문장 탭(`bookId` nil)은 제 `NavigationStack`을 갖고, 한 책으로 연 것은 부른 쪽 스택에 S13을 쌓는다.
struct MySentencesView: View {
    let bookId: String?
    @Environment(AppModel.self) private var appModel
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
                            .navigationDestination(for: HighlightRoute.self) { route in
                                HighlightDetailView(id: route.highlightId)
                            }
                    }
                    .environment(\.openHighlight) { model.openHighlight(id: $0.highlightId) }
                } else {
                    // 부른 쪽 스택(서재 등)이 S13 목적지와 `openHighlight`를 갖는다.
                    screen(model, open: openInParent)
                }
            } else {
                ProgressView()
            }
        }
        .task {
            let model =
                self.model
                ?? MySentencesModel(
                    highlightsAPI: appModel.highlightsAPI,
                    booksAPI: appModel.allBooksAPI,
                    bookId: bookId
                )
            self.model = model
            await model.onAppear()
        }
        .onChange(of: appModel.lastHighlightChange) { _, event in
            guard let event else { return }
            model?.apply(event.change)
        }
    }

    private func screen(_ model: MySentencesModel, open: @escaping @MainActor (HighlightRoute) -> Void) -> some View {
        MySentencesContent(model: model, open: open)
            .navigationTitle("내 문장")
    }
}

private struct MySentencesContent: View {
    @Bindable var model: MySentencesModel
    let open: @MainActor (HighlightRoute) -> Void

    var body: some View {
        content
            .searchable(text: searchBinding, prompt: "문장, 책 제목, 저자 검색")
            .sheet(isPresented: $model.isBookSheetPresented) {
                BookFilterSheet(model: model)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .failed:
            if let failure = model.failure {
                ContentUnavailableView {
                    Label(failure.title, systemImage: "exclamationmark.triangle")
                } description: {
                    if let detail = failure.detail { Text(detail) }
                } actions: {
                    Button("다시 해 보기") { Task { await model.retry() } }
                        .dsPrimary()
                }
            }
        case .loaded:
            list
        }
    }

    private var searchBinding: Binding<String> {
        Binding(
            get: { model.searchText },
            set: { model.updateSearchText($0) }
        )
    }

    private var list: some View {
        List {
            Section {
                if let searchError = model.searchError {
                    Text(searchError)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                if let empty = model.emptyState {
                    ContentUnavailableView(
                        empty.title,
                        systemImage: "quote.opening",
                        description: empty.detail.map { Text($0) }
                    )
                }
                ForEach(model.rows) { row in
                    Button {
                        open(HighlightRoute(highlightId: row.id))
                    } label: {
                        MySentenceRow(row: row)
                    }
                    .foregroundStyle(DSColor.ink)
                    .task { await model.rowDidAppear(id: row.id) }
                }
                if let message = model.loadMoreMessage {
                    HStack {
                        Text(message).foregroundStyle(DSColor.inkSecondary)
                        Spacer()
                        Button("다시 해 보기") { Task { await model.retryMore() } }
                    }
                    .font(.subheadline)
                }
            } header: {
                HStack {
                    Text(model.header)
                    Spacer()
                    Button {
                        model.isBookSheetPresented = true
                    } label: {
                        Label(model.chipTitle, systemImage: "chevron.down")
                            .labelStyle(.titleAndIcon)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }
        }
        .listStyle(.plain)
        .refreshable { await model.refresh() }
    }
}

/// 목록 줄. 문장 최대 4줄, 아래 출처와 남긴 날.
struct MySentenceRow: View {
    let row: MySentencesModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(row.text)
                .sentenceStyle(.sentence)
                .lineLimit(4)
            HStack {
                if let source = row.source {
                    Text(source)
                }
                Spacer()
                Text(row.savedText)
            }
            .font(.footnote)
            .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(.vertical, DSSpacing.s1)
    }
}
