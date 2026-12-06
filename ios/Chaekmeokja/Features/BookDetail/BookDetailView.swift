import APIClient
import DesignSystem
import SwiftUI

extension EnvironmentValues {
    /// S15에서 책을 고치거나, 상태를 바꾸거나, 지웠을 때. 서재 스택이 넣는다(서재가 다음에 보일 때 다시 부른다).
    @Entry var bookChanged: @MainActor () -> Void = {}
    /// S15의 지우기가 204 또는 404일 때. 스택을 가진 앞 화면이 넣는다(그 책 상세부터 닫는다).
    @Entry var bookDeleted: @MainActor (String) -> Void = { _ in }
}

/// 책 상세(S15). 모양은 `v2-BookDetail`, `v2-LoadError` 보드. 서재 스택에 쌓인다.
struct BookDetailView: View {
    let id: String
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @Environment(\.openHighlight) private var openRoute
    @Environment(\.bookChanged) private var bookChanged
    @Environment(\.bookDeleted) private var bookDeleted

    var body: some View {
        // 모델을 첫 그림 전에 만든다. 앞서 받은 책이면 밀려 들어오는 첫 장면부터 내용이 보인다(SEO-212).
        BookDetailScreen {
            BookDetailModel(
                id: id,
                store: dataStore,
                titleMaxLength: appModel.config?.bookTitleMaxLength,
                authorMaxLength: appModel.config?.bookAuthorMaxLength,
                openRoute: openRoute,
                // 서재는 다음에 보일 때 다시 부른다. 다른 화면은 `DataStore`의 책을 읽어 바로 바뀐다.
                onBookChanged: { [bookChanged] in bookChanged() },
                onDeleted: { [id, bookDeleted] in bookDeleted(id) },
                sessionStartAPI: appModel.sessionStartAPI,
                presentSession: { [appModel] in appModel.presentSession($0) },
                bookSearchAPI: appModel.bookSearch
            )
        }
    }
}

/// 모델을 쥔 화면. 처음 보일 때 한 번 만든 모델만 남는다.
/// 모델은 init에서 늘 넣는다. 옵셔널은 앞 꼴(`.task`에서 만들던 때)의 제목 줄을 그대로 두려고 남겼다(SEO-161 V34가 그 줄을 본다).
private struct BookDetailScreen: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: BookDetailModel?
    /// 처음 보인 뒤 다시 보이면(S18 등에서 돌아옴) 해보기 칸을 다시 부른다.
    @State private var hasAppeared = false

    init(makeModel: () -> BookDetailModel) {
        _model = State(initialValue: makeModel())
    }

    var body: some View {
        Group {
            if let model {
                BookDetailContent(model: model)
            }
        }
        // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다(SEO-209).
        .dsPhaseTransition(model?.phase)
        // 내리면 큰 제목이 사라져 어느 책인지 안 보인다. 위 막대에도 책 제목을 둔다(QA10-06).
        .navigationTitle(model?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task { await model?.onAppear() }
        // 이 책으로 시작한 세션이 닫히면 다시 부른다(다 읽은 책 → 읽는 중, LIB-07). 서재와 같은 방법.
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed, let model { Task { await model.sessionDidClose() } }
        }
        .onAppear {
            if hasAppeared, let model { Task { await model.didBecomeVisible() } }
            hasAppeared = true
        }
    }
}

private struct BookDetailContent: View {
    @Bindable var model: BookDetailModel

    var body: some View {
        phaseContent
            .toolbar {
                if model.phase == .loaded {
                    ToolbarItem(placement: .topBarTrailing) { menu }
                }
            }
            .sheet(isPresented: $model.isEditSheetPresented) {
                BookEditSheet(model: model)
            }
            // 독서 기록 줄로 여는 지난 독서의 결산.
            .fullScreenCover(item: $model.summaryTarget) { target in
                SummaryRevisitView(sessionId: target.id) { model.closeSummary() }
            }
            .alert(model.deleteConfirmTitle, isPresented: $model.isDeleteConfirmPresented) {
                Button(String(localized: .bookDetailCancel), role: .cancel) { model.cancelDelete() }
                Button(String(localized: .bookDetailDeleteConfirm), role: .destructive) {
                    Task { await model.confirmDelete() }
                }
            } message: {
                Text(model.deleteConfirmMessage)
            }
            .alert(
                model.openSessionAlert?.title ?? "",
                isPresented: Binding(
                    get: { model.openSessionAlert != nil },
                    set: { if !$0 { model.dismissAlert() } }
                ),
                presenting: model.openSessionAlert
            ) { _ in
                Button(String(localized: .bookDetailDismiss)) { model.dismissAlert() }
            } message: { alert in
                Text(alert.message)
            }
            #if DEBUG
                .screenFailingAction(when: model.phase == .loaded) { await model.confirmDelete() }
            #endif
    }

    /// 더 보기 메뉴(`v2-BookMenu`).
    private var menu: some View {
        Menu(String(localized: .bookDetailMore), systemImage: "ellipsis") {
            Button(String(localized: .bookDetailMenuEdit), systemImage: "pencil") { model.startEditing() }
            Button(model.menuStatusTitle, systemImage: model.menuStatusIcon) {
                Task { await model.toggleBookStatus() }
            }
            Button(String(localized: .bookDetailMenuDelete), systemImage: "trash", role: .destructive) {
                model.startDelete()
            }
        }
        .disabled(!model.isMenuEnabled)
    }

    @ViewBuilder
    private var phaseContent: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .notFound:
            // 버튼 없이 뒤로 가기로 나간다(SEO-230).
            DSEmptyState(title: model.notFoundMessage ?? "", systemImage: "trash")
        case .failed:
            LoadFailedState(title: model.failureMessage ?? "") { Task { await model.retry() } }
        case .loaded:
            loaded
                .dsBottomBar { startReadingBar }
        }
    }

    /// 아래 버튼 자리(`DSBottomBar`) 안의 것. 서재 `LibraryView.startReadingBar`와 같은 떠 있는 버튼(LIB-07, 개선 시안 1-A).
    /// 여백과 간격은 바가 정한다.
    @ViewBuilder
    private var startReadingBar: some View {
        if let error = model.startReadingError {
            Text(error)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.warning)
        }
        Button {
            Task { await model.startReading() }
        } label: {
            Label(model.startReadingTitle, systemImage: "book.fill")
                .padding(.horizontal, DSSpacing.s2)
        }
        .dsGlass(prominent: true)
        // 가장 큰 글자에서 떠 있는 버튼이 본문을 많이 가리지 않게 상한을 둔다(서재와 같음, QA4-06).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .disabled(!model.canStartReading)
    }

    private var loaded: some View {
        List {
            // 지우기·상태 바꾸기 실패는 알림창이 아니라 내용 맨 위 한 줄(SEO-230).
            if let error = model.deleteError ?? model.statusError {
                DSInlineError(error)
                    .listRowBackground(Color.clear)
            }
            header
                .listRowBackground(Color.clear)
                // 책 색 머리는 아래 섹션 카드와 같은 너비(SEO-228).
                .listRowInsets(EdgeInsets())
            if model.showsSessions {
                Section {
                    DSCardTitle(String(localized: .bookDetailSectionSessions))
                    ForEach(model.sessionRows) { row in
                        // 누르면 그 독서의 결산을 다시 본다.
                        Button {
                            model.openSummary(sessionId: row.id)
                        } label: {
                            DSNavRow {
                                HStack {
                                    VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                        Text(row.dateText)
                                            .foregroundStyle(DSColor.ink)
                                        Text(row.highlightCountText)
                                            .dsTextStyle(.body)
                                            .foregroundStyle(DSColor.inkSecondary)
                                    }
                                    Spacer()
                                    Text(row.readTimeText)
                                        .monospacedDigit()
                                        .foregroundStyle(DSColor.inkSecondary)
                                }
                            }
                        }
                        .accessibilityHint(String(localized: .bookDetailSessionOpenHint))
                    }
                    // 목록 끝 펼침 줄. 접힘이면 "기록 N개 더 보기", 편 뒤에는 "접기"(SEO-228).
                    if let more = model.moreSessionsText {
                        DSDisclosureRow(more, isExpanded: false, copy: BookDetailModel.disclosureCopy) {
                            model.showAllSessions()
                        }
                    } else if model.showsCollapseSessions {
                        DSDisclosureRow(
                            String(localized: .bookDetailCollapse), isExpanded: true,
                            copy: BookDetailModel.disclosureCopy
                        ) {
                            model.hideAllSessions()
                        }
                    }
                    if let limit = model.sessionsLimitText {
                        Text(limit)
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
            }
            if let hint = model.emptyHintText {
                Section {
                    DSCardTitle(String(localized: .bookDetailSectionHighlights))
                    Text(hint)
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            if model.showsHighlightsFailure {
                Section {
                    // 큰 글자에서는 문구와 버튼을 위아래로 둔다.
                    ViewThatFits(in: .horizontal) {
                        HStack {
                            highlightsFailureText
                            Spacer()
                            highlightsRetryButton
                        }
                        VStack(alignment: .leading, spacing: DSSpacing.s2) {
                            highlightsFailureText
                            highlightsRetryButton
                        }
                    }
                }
            }
            if model.showsHighlights {
                Section {
                    DSCardTitle(String(localized: .bookDetailSectionHighlights))
                    ForEach(model.highlightRows) { row in
                        Button {
                            model.selectHighlight(id: row.id)
                        } label: {
                            // 이 책의 문장은 본명조(QA4-04). 아래에 쪽.
                            SentenceRow(text: row.text, source: row.pageText, lineLimit: nil)
                        }
                        .buttonStyle(.plain)
                    }
                    // 다른 화면으로 가는 섹션 끝 줄(SEO-228). 꺾쇠는 `DSNavRow`가 그린다.
                    if let all = model.allHighlightsText {
                        NavigationLink {
                            MySentencesView(bookId: model.id)
                        } label: {
                            DSNavRow { Text(all) }
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    }
                }
            }
            if model.showsActions {
                Section {
                    DSCardTitle(String(localized: .bookDetailSectionActions))
                    ForEach(model.actionRows) { row in
                        // 해보기 탭, 문장 상세(S13)와 같은 줄: 체크 원 + 문구. 원은 보기 전용, 누르면 S18(QA13-11).
                        DSActionRow(
                            title: row.content,
                            isDone: row.isDone,
                            copy: .init(
                                markDone: String(localized: .actionListMarkDone),
                                markedDone: String(localized: .actionListMarkedDone)),
                            onOpen: { model.selectAction(id: row.id) }
                        )
                        .accessibilityElement(children: .combine)
                        .accessibilityValue(row.statusText)
                    }
                    if let all = model.allActionsText {
                        NavigationLink {
                            BookActionListView(bookId: model.id, title: model.title)
                        } label: {
                            DSNavRow { Text(all) }
                        }
                        .navigationLinkIndicatorVisibility(.hidden)
                    }
                }
            }
        }
        .dsListBackground()
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            headerRow
        }
    }

    /// 문장 칸만 실패하면 그 칸 자리에 한 줄(SEO-230).
    private var highlightsFailureText: some View {
        DSInlineError(String(localized: .bookDetailHighlightsFailed))
    }

    /// 본문 동작은 캡슐. 아래 떠 있는 주 버튼이 있어 옅은 캡슐(SEO-228).
    private var highlightsRetryButton: some View {
        Button(ErrorText.retry, systemImage: "arrow.clockwise") { Task { await model.retryHighlights() } }
            .dsCapsule()
    }

    /// 책 색 머리(SEO-228). 면 색은 서재 표지와 같은 책 색이다(QA4-08).
    private var headerRow: some View {
        BookTintHeader(
            title: model.title,
            author: model.authorText,
            paletteIndex: model.headerPaletteIndex,
            status: StatusChip(model.statusChipText),
            coverURL: model.book?.coverUrl,
            publisher: model.book?.publisher
        )
    }
}

/// "해보기 N개 모두 보기": S14 목록 화면을 이 책으로 거른 것. 머리는 책 제목, 탭 바는 남긴다(IOS-23).
struct BookActionListView: View {
    let bookId: String
    let title: String
    @Environment(DataStore.self) private var dataStore

    var body: some View {
        ActionListView(
            model: ActionListModel(store: dataStore, bookId: bookId),
            title: title,
            isRoot: false
        )
    }
}
