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
            } else {
                DSLoadingState()
                    .background(DSColor.bg)
            }
        }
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
            // 한 책으로 연 것은 작은 제목(IOS-28). 문장 탭의 큰 제목은 안쪽 `tabTitle`이 윗줄 왼쪽에 둔다(SEO-252).
            .navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)
            .toolbar {
                // 세 탭 모두 윗줄 오른쪽에 설정 버튼. 사용 안내는 서재에만 둔다(SEO-252).
                if bookId == nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button(String(localized: .librarySettings), systemImage: "gearshape") { model.openSettings() }
                    }
                }
            }
    }
}

private struct MySentencesContent: View {
    @Bindable var model: MySentencesModel
    let open: @MainActor (HighlightRoute) -> Void
    @Environment(AppModel.self) private var appModel

    var body: some View {
        content
            // 로딩과 실패에도 목록과 같은 회색 묶음 배경(QA2-18과 같은 까닭)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(DSColor.bg)
            .modifier(SearchField(isShown: model.showsTools, text: searchBinding))
            // 불러오는 중, 실패, 빈 상태, 목록 사이를 흐려지며 바꾼다. 같은 화면 안 단계다(SEO-209).
            .dsPhaseTransition(model.phase, model.emptyState == nil)
            .sheet(isPresented: $model.isBookSheetPresented) {
                BookFilterSheet(model: model)
            }
            // 빈 상태와 불러오는 중에도 큰 제목을 같은 자리에 둔다(QA13-10, SEO-227).
            .tabTitle(String(localized: .mySentencesTitle), isShown: model.bookId == nil)
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .failed, .notFound:
            if let failure = model.failure {
                LoadFailedState(title: failure.title) { Task { await model.retry() } }
            }
        case .loaded:
            if !model.showsTools, let empty = model.emptyState {
                // 세 탭 빈 상태와 같은 틀: 카드 없이 가운데, 다음 할 일 하나(QA13-10).
                // 목록 밖이라도 당겨 새로 고칠 수 있게 스크롤 뷰에 담는다.
                ScrollView {
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "quote.opening") {
                        Button(String(localized: .mySentencesGoToLibrary)) { appModel.selectedTab = .library }
                            .dsSecondary()
                    }
                    .containerRelativeFrame(.vertical)
                }
                .refreshable { await model.refresh() }
            } else {
                list
            }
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
                        .dsTextStyle(.note)
                        .foregroundStyle(DSColor.warning)
                }
                if let empty = model.emptyState {
                    DSEmptyState(title: empty.title, detail: empty.detail, systemImage: "quote.opening")
                        // 빈 상태는 목록 줄이 아니다. 줄 구분선과 줄 배경을 그리지 않는다(QA1-09, QA1-12).
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                ForEach(model.rows) { row in
                    Button {
                        open(HighlightRoute(highlightId: row.id))
                    } label: {
                        // 문장 최대 4줄, 아래 출처와 남긴 날 한 줄(`D-Merged`, `Quote-Mark` 1안). 줄마다 카드 면에 담는다.
                        VStack(alignment: .leading, spacing: DSSpacing.s2) {
                            SentenceRow(text: row.text, source: row.sourceText, timeText: row.dateText, lineLimit: 4)
                            // 감상이 있으면 아래에 울림과 감정 한 줄(SEO-256). 한 줄 감상은 상세에서만.
                            if let feeling = row.feeling {
                                FeelingLine(feeling)
                                    .padding(.bottom, DSSpacing.s1)
                            }
                        }
                        .padding(.horizontal, DSSpacing.s5)
                        .padding(.vertical, DSSpacing.s3)
                        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                        .dsCardShadow()
                    }
                    .buttonStyle(.plain)
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                    // 목록 칸이 이미 좌우 16pt를 띄운다. 줄 여백을 더하면 카드가 검색창보다 안쪽에 선다(QA3-03).
                    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                    .task { await model.rowDidAppear(id: row.id) }
                }
                // 다음 쪽을 받는 동안 끝 줄 자리에 작은 돌림표. 실패하면 같은 자리에 실패 줄(SEO-231).
                if model.isLoadingMore {
                    DSLoadingMoreRow()
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                } else if let message = model.loadMoreMessage {
                    HStack {
                        Text(message).foregroundStyle(DSColor.inkSecondary)
                        Spacer()
                        // 본문 동작은 캡슐(SEO-228).
                        Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.retryMore() } }
                            .dsCapsule()
                    }
                    .dsTextStyle(.body)
                }
            } header: {
                // 가장 큰 글자에서 한 줄에 들어가지 않으면 위아래로 놓는다(QA13-14).
                ViewThatFits(in: .horizontal) {
                    HStack {
                        DSSectionHeader(model.header)
                        Spacer()
                        bookChip
                    }
                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                        DSSectionHeader(model.header)
                        bookChip
                    }
                }
            }
        }
        .dsListBackground()
        // 서재, 해보기 탭과 같은 기본 목록 모양(QA1-12).
        .refreshable { await model.refresh() }
    }

    private var bookChip: some View {
        Button {
            Task { await model.openBookSheet() }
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

/// 검색창은 찾을 문장이 있을 때만 둔다(QA13-10).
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
