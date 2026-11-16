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
            } else {
                ProgressView()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DSColor.bg)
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
            // 문장 탭은 큰 제목, 한 책으로 연 것은 작은 제목(IOS-28).
            .navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)
    }
}

private struct MySentencesContent: View {
    @Bindable var model: MySentencesModel
    let open: @MainActor (HighlightRoute) -> Void

    var body: some View {
        content
            // 로딩과 실패에도 목록과 같은 회색 묶음 배경(QA2-18과 같은 까닭)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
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
                        .foregroundStyle(DSColor.warning)
                }
                if let empty = model.emptyState {
                    ContentUnavailableView(
                        empty.title,
                        systemImage: "quote.opening",
                        description: empty.detail.map { Text($0) }
                    )
                    // 빈 상태는 목록 줄이 아니다. 줄 구분선과 줄 배경을 그리지 않는다(QA1-09, QA1-12).
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
                ForEach(model.rows) { row in
                    Button {
                        open(HighlightRoute(highlightId: row.id))
                    } label: {
                        MySentenceCard(row: row)
                    }
                    .buttonStyle(.plain)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    // 목록 칸이 이미 좌우 16pt를 띄운다. 줄 여백을 더하면 카드가 검색창보다 안쪽에 선다(QA3-03).
                    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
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
                        // 풀다운 버튼은 글자 뒤에 화살표(HIG Pull-down buttons, QA4-13).
                        HStack(spacing: DSSpacing.s1) {
                            Text(model.chipTitle)
                            Image(systemName: "chevron.down").imageScale(.small)
                        }
                    }
                    .dsText()
                }
            }
        }
        // 서재, 해보기 탭과 같은 기본 목록 모양(QA1-12).
        .refreshable { await model.refresh() }
        .tabObject(title: "내 문장", isShown: model.bookId == nil) { HighlightPaperObject() }
    }
}

/// 문장 카드. 문장 최대 4줄, 아래 출처와 남긴 날 한 줄. 장식 따옴표와 색 막대는 두지 않는다(`D-Merged`, `Quote-Mark` 1안).
struct MySentenceCard: View {
    let row: MySentencesModel.Row

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(row.text)
                .sentenceStyle(.sentence)
                .foregroundStyle(DSColor.ink)
                .multilineTextAlignment(.leading)
                .lineLimit(4)
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                if let source = row.sourceText {
                    Text(source)
                }
                Spacer(minLength: DSSpacing.s2)
                Text(row.dateText)
                    // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                    .layoutPriority(1)
            }
            .font(.caption)
            .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(.horizontal, DSSpacing.s5)
        .padding(.vertical, DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .contentShape(Rectangle())
    }
}
