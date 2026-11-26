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
    @State private var model: BookDetailModel?
    /// 처음 보인 뒤 다시 보이면(S18 등에서 돌아옴) 해보기 칸을 다시 부른다.
    @State private var hasAppeared = false
    /// 이 화면이 보낸 데이터 바뀜 알림의 표시. 자기 알림은 듣지 않는다.
    @State private var changeOrigin = UUID()

    var body: some View {
        Group {
            if let model {
                BookDetailContent(model: model)
            } else {
                ProgressView()
            }
        }
        // 내리면 큰 제목이 사라져 어느 책인지 안 보인다. 위 막대에도 책 제목을 둔다(QA10-06).
        .navigationTitle(model?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model =
                self.model
                ?? BookDetailModel(
                    id: id,
                    store: dataStore,
                    bookDetailAPI: appModel.bookDetailAPI,
                    bookEditAPI: appModel.bookEditAPI,
                    actionsAPI: appModel.actionsAPI,
                    titleMaxLength: appModel.config?.bookTitleMaxLength,
                    authorMaxLength: appModel.config?.bookAuthorMaxLength,
                    openRoute: openRoute,
                    // 서재는 다음에 보일 때 다시 부르고, 다른 탭(내 문장, 해보기)과 쌓인 상세는 알림으로 다시 받는다.
                    onBookChanged: { [id, appModel, changeOrigin, bookChanged] in
                        bookChanged()
                        appModel.publish(.book(id: id), origin: changeOrigin)
                    },
                    onDeleted: { [id, bookDeleted] in bookDeleted(id) },
                    sessionStartAPI: appModel.sessionStartAPI,
                    presentSession: { [appModel] in appModel.presentSession($0) }
                )
            self.model = model
            await model.onAppear()
        }
        // 이 책으로 시작한 세션이 닫히면 다시 부른다(다 읽은 책 → 읽는 중, LIB-07). 서재와 같은 방법.
        .onChange(of: appModel.presentedSession == nil) { wasClosed, isClosed in
            if isClosed, !wasClosed, let model { Task { await model.sessionDidClose() } }
        }
        // 문장 상세에서 문장을, 해보기 상세나 해보기 탭에서 해보기를 바꾸면 문장 칸, 해보기 칸, 개수를 다시 받는다.
        .onDataChange(origin: changeOrigin) { change in
            guard change.isHighlight || change.isAction, let model else { return }
            Task { await model.highlightDidChange() }
        }
        .onAppear {
            if hasAppeared, let model {
                // 문장을 지워 문장 수가 오래됐으면 다 다시 받고, 아니면 해보기 칸만.
                if model.isHighlightCountStale {
                    Task { await model.reload() }
                } else {
                    Task { await model.returnedFromAction() }
                }
            }
            hasAppeared = true
        }
    }
}

private struct BookDetailContent: View {
    @Bindable var model: BookDetailModel
    @Environment(\.dismiss) private var dismiss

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
    }

    /// 더 보기 메뉴(`v2-BookMenu`).
    private var menu: some View {
        Menu("더 보기", systemImage: "ellipsis") {
            Button(String(localized: .bookDetailMenuEdit), systemImage: "pencil") { model.startEditing() }
            Button(model.menuStatusTitle, systemImage: "checkmark.circle") {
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
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notFound:
            ContentUnavailableView {
                Label(model.notFoundMessage ?? "", systemImage: "questionmark.circle")
            } actions: {
                Button(String(localized: .bookDetailBack)) { dismiss() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label(model.failureMessage ?? "", systemImage: "exclamationmark.triangle")
            } description: {
                Text(.bookDetailRetryLater)
            } actions: {
                Button(String(localized: .bookDetailRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loaded:
            loaded
                .safeAreaInset(edge: .bottom) { startReadingBar }
        }
    }

    /// 서재 `LibraryView.startReadingBar`와 같은 떠 있는 버튼(LIB-07, 개선 시안 1-A).
    private var startReadingBar: some View {
        VStack(spacing: DSSpacing.s2) {
            if let error = model.startReadingError {
                Text(error)
                    .font(.footnote)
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
        .padding(DSSpacing.s4)
    }

    private var loaded: some View {
        List {
            header
                .listRowBackground(Color.clear)
                // 표지가 아래 섹션 머리와 카드 안 글자와 같은 선에 서게(행 칸 16pt + 줄 여백 16pt).
                .listRowInsets(EdgeInsets(top: 0, leading: DSSpacing.s4, bottom: 0, trailing: DSSpacing.s4))
            if model.showsSessions {
                Section(String(localized: .bookDetailSectionSessions)) {
                    ForEach(model.sessionRows) { row in
                        HStack {
                            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                Text(row.dateText)
                                Text(row.highlightCountText)
                                    .font(.subheadline)
                                    .foregroundStyle(DSColor.inkSecondary)
                            }
                            Spacer()
                            Text(row.readTimeText)
                                .monospacedDigit()
                                .foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                    if let more = model.moreSessionsText {
                        Button(more) { model.showAllSessions() }
                            .foregroundStyle(DSColor.brand)
                    } else if model.showsCollapseSessions {
                        Button("접기") { model.hideAllSessions() }
                            .foregroundStyle(DSColor.brand)
                    }
                    if let limit = model.sessionsLimitText {
                        Text(limit)
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
            }
            if let hint = model.emptyHintText {
                Section {
                    Text(hint)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            if model.showsHighlightsFailure {
                Section(String(localized: .bookDetailSectionHighlights)) {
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
                Section(String(localized: .bookDetailSectionHighlights)) {
                    ForEach(model.highlightRows) { row in
                        Button {
                            model.selectHighlight(id: row.id)
                        } label: {
                            twoLineRow(row.text, row.pageText, isSentence: true)
                        }
                        .buttonStyle(.plain)
                    }
                    if let all = model.allHighlightsText {
                        NavigationLink(all) {
                            MySentencesView(bookId: model.id)
                        }
                        .foregroundStyle(DSColor.brand)
                    }
                }
            }
            if model.showsActions {
                Section(String(localized: .bookDetailSectionActions)) {
                    ForEach(model.actionRows) { row in
                        // 문장 상세(S13)와 같은 줄: 체크 원 + 문구. 원은 보기 전용, 누르면 S18(QA13-11).
                        Button {
                            model.selectAction(id: row.id)
                        } label: {
                            Label {
                                Text(row.content).foregroundStyle(DSColor.ink)
                            } icon: {
                                DSCheckMark(isOn: row.isDone, font: nil)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(row.statusText)
                    }
                    if let all = model.allActionsText {
                        NavigationLink(all) {
                            BookActionListView(bookId: model.id, title: model.title)
                        }
                        .foregroundStyle(DSColor.brand)
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            headerRow
            if let error = model.statusError ?? model.deleteError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
            }
        }
    }

    private var highlightsFailureText: some View {
        Text(.bookDetailHighlightsFailed)
            .font(.subheadline)
            .foregroundStyle(DSColor.inkSecondary)
    }

    private var highlightsRetryButton: some View {
        Button(String(localized: .bookDetailRetry)) { Task { await model.retryHighlights() } }
            .foregroundStyle(DSColor.brand)
    }

    private var headerRow: some View {
        HStack(alignment: .bottom, spacing: DSSpacing.s3) {
            // 서재와 같은 색 표지. 색은 책 ID로 늘 같다(QA4-08).
            BookCover(title: model.title, paletteIndex: BookCoverPalette.index(for: model.id))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                StatusChip(model.statusChipText)
                Text(model.title)
                    .font(.title2.weight(.bold))
                if let author = model.authorText {
                    Text(author)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer()
        }
        .padding(.vertical, DSSpacing.s2)
    }

    private func twoLineRow(_ title: String, _ detail: String?, isSentence: Bool = false) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                // 이 책의 문장은 본명조(QA4-04).
                Group {
                    if isSentence {
                        Text(title).sentenceStyle(.body)
                    } else {
                        Text(title)
                    }
                }
                .foregroundStyle(DSColor.ink)
                if let detail {
                    Text(detail)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer()
        }
        .contentShape(Rectangle())
    }
}

/// "해보기 N개 모두 보기": S14 목록 화면을 이 책으로 거른 것. 머리는 책 제목, 탭 바는 남긴다(IOS-23).
struct BookActionListView: View {
    let bookId: String
    let title: String
    @Environment(AppModel.self) private var appModel

    var body: some View {
        ActionListView(
            model: ActionListModel(actionsAPI: appModel.actionsAPI, bookId: bookId),
            title: title,
            isRoot: false
        )
    }
}
