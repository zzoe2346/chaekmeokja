import APIClient
import DesignSystem
import SwiftUI

extension EnvironmentValues {
    /// 문장 상세를 쌓는 곳. 스택을 가진 화면(문장 탭, 서재, 복습 카드)이 넣는다.
    @Entry var openHighlight: @MainActor (HighlightRoute) -> Void = { _ in }
}

/// 문장 상세(S13). 모양은 `v2-HighlightDetail`, `v2-HighlightMenu` 보드.
///
/// 다른 폴더가 `HighlightDetailView(id:onSelectAction:)`로 연다. 해보기 줄은 `onSelectAction`이 nil이면 누를 수 없다.
struct HighlightDetailView: View {
    let id: String
    let onSelectAction: (@MainActor (String) -> Void)?
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @Environment(\.openHighlight) private var openHighlight
    @Environment(\.dismiss) private var dismiss

    init(id: String, onSelectAction: (@MainActor (String) -> Void)? = nil) {
        self.id = id
        self.onSelectAction = onSelectAction
    }

    var body: some View {
        // 모델을 첫 그림 전에 만든다. 앞서 받은 문장이면 밀려 들어오는 첫 장면부터 본문이 보인다(SEO-212).
        HighlightDetailScreen {
            HighlightDetailModel(
                id: id,
                store: dataStore,
                openHighlight: openHighlight,
                onSelectAction: onSelectAction,
                photoLoader: appModel.photoLoader,
                editMaxLength: appModel.config?.highlightEditMaxLength,
                feelingMemoMaxLength: appModel.config?.feelingMemoMaxLength,
                photosAPI: appModel.photosAPI,
                onDismiss: { dismiss() }
            )
        }
    }
}

/// 모델을 쥔 화면. 처음 보일 때 한 번 만든 모델만 남는다.
private struct HighlightDetailScreen: View {
    @State private var model: HighlightDetailModel

    init(makeModel: () -> HighlightDetailModel) {
        _model = State(initialValue: makeModel())
    }

    var body: some View {
        HighlightDetailContent(model: model)
            // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다(SEO-209).
            .dsPhaseTransition(model.phase)
            // 위 막대가 비어 있으면 어떤 화면인지 바로 안 보인다. 하단 탭과 같은 말로 둔다(QA10-07).
            .navigationTitle(String(localized: .highlightNavigationTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if model.phase == .loaded {
                    ToolbarItem(placement: .topBarTrailing) {
                        HighlightMenu(model: model)
                    }
                }
            }
            .task { await model.onAppear() }
            #if DEBUG
                .screenFailingAction(when: model.phase == .loaded) { await model.confirmDelete() }
            #endif
            // 한 줄 감상을 쓰다 바로 뒤로 가도 저장한다(포커스가 빠지기 전에 화면이 사라질 수 있다).
            .onDisappear { Task { await model.saveFeelingMemo() } }
    }
}

/// 더 보기 메뉴. 모양은 `v2-HighlightMenu` 보드.
private struct HighlightMenu: View {
    let model: HighlightDetailModel

    var body: some View {
        Menu(String(localized: .highlightMore), systemImage: "ellipsis") {
            ForEach(model.menuItems, id: \.self) { item in
                switch item {
                case .editText:
                    Button(String(localized: .highlightEditText), systemImage: "pencil") { model.startEdit() }
                case .changePage:
                    Button(String(localized: .highlightChangePage), systemImage: "number") { model.startPageEdit() }
                case .delete:
                    Button(String(localized: .highlightMenuDelete), systemImage: "trash", role: .destructive) {
                        model.startDelete()
                    }
                }
            }
        }
        .disabled(!model.isMenuEnabled)
    }
}

private struct HighlightDetailContent: View {
    @Bindable var model: HighlightDetailModel
    /// 사진 작은 그림 → 원본 보기 확대 전환(ADR 0039가 확대를 허락한 유일한 곳).
    @Namespace private var photoZoom

    var body: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .deleted:
            DSEmptyState(title: model.statusMessage ?? "", systemImage: "trash")
        case .failed:
            LoadFailedState(title: model.statusMessage ?? "") { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        List {
            // 지우기·쪽수 저장 실패는 알림창이 아니라 내용 맨 위 한 줄(SEO-230).
            if let error = model.deleteError ?? model.pageError {
                Section {
                    DSInlineError(error)
                }
            }
            if let detail = model.detail {
                Section {
                    Text(detail.text)
                        .sentenceStyle(SentenceLength.tier(detail.text).style)
                        .textSelection(.enabled)
                }
                Section {
                    Button {
                        Task { await model.openPhoto() }
                    } label: {
                        bookLine
                    }
                    .disabled(!model.hasPhoto)
                    .foregroundStyle(DSColor.ink)
                }
                FeelingSection(editor: model.feelingEditor)
            }
            sections
        }
        .alert(String(localized: .highlightPageAlertTitle), isPresented: $model.isPageAlertPresented) {
            TextField(String(localized: .highlightPagePlaceholder), text: $model.pageText)
                .keyboardType(.numberPad)
            Button(String(localized: .highlightCancel), role: .cancel) {}
            Button(String(localized: .highlightSave)) { Task { await model.savePage() } }
                .disabled(!model.canSavePage)
        }
        .alert(HighlightDetailModel.deleteConfirmTitle, isPresented: $model.isDeleteConfirmPresented) {
            Button(String(localized: .highlightCancel), role: .cancel) { model.cancelDelete() }
            Button(String(localized: .highlightDeleteConfirm), role: .destructive) {
                Task { await model.confirmDelete() }
            }
            .disabled(model.isDeleting)
        } message: {
            Text(HighlightDetailModel.deleteConfirmMessage)
        }
        // 감상 저장 실패는 화면 아래 띠(SEO-230). 칸(`Section`)에는 띠를 붙일 수 없어 목록에 붙인다.
        .feelingErrorToast(model.feelingEditor)
        .sheet(isPresented: $model.isEditSheetPresented) {
            HighlightEditSheet(model: model)
        }
        .dsZoomCover(isPresented: $model.isPhotoViewerPresented, sourceID: model.id, in: photoZoom) {
            PhotoViewer(model: model)
        }
    }

    private var bookLine: some View {
        HStack(spacing: DSSpacing.s3) {
            if model.hasPhoto {
                PhotoThumbnail(state: model.photoState)
                    .dsZoomSource(id: model.id, in: photoZoom)
                    .task { await model.loadThumbnail() }
            }
            // 출처와 날짜는 한 줄, 날짜가 오른쪽(QA13-08).
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                if let source = model.sourceLine {
                    Text(source).dsTextStyle(.meta)
                }
                Spacer(minLength: DSSpacing.s2)
                if let date = model.dateLine {
                    Text(date)
                        .dsTextStyle(.meta)
                        .foregroundStyle(DSColor.inkSecondary)
                        // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                        .layoutPriority(1)
                }
            }
            if model.hasPhoto {
                Text(.highlightPhotoOriginal)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private var sections: some View {
        if !model.actions.isEmpty {
            Section(String(localized: .highlightSectionActions)) {
                ForEach(model.actions) { action in
                    actionRow(action)
                }
            }
        }
        if !model.similar.isEmpty {
            Section(String(localized: .highlightSectionSimilar)) {
                ForEach(model.similar) { item in
                    Button {
                        model.selectSimilar(id: item.id)
                    } label: {
                        SentenceRow(text: item.text, source: item.source, lineLimit: nil)
                    }
                }
            }
        }
    }

    /// 해보기 탭, 책 상세와 같은 줄. 원은 보기 전용, 누를 수 있으면 줄을 누르면 S18.
    private func actionRow(_ action: HighlightDetailModel.ActionRow) -> some View {
        DSActionRow(
            title: action.content,
            isDone: action.isDone,
            copy: .init(
                markDone: String(localized: .actionListMarkDone), markedDone: String(localized: .actionListMarkedDone)),
            onOpen: model.canSelectAction ? { model.selectAction(id: action.id) } : nil
        )
    }
}
