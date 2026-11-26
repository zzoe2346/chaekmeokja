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
    @Environment(\.openHighlight) private var openHighlight
    @Environment(\.dismiss) private var dismiss
    @State private var model: HighlightDetailModel?
    /// 이 화면이 보낸 데이터 바뀜 알림의 표시. 자기 알림은 듣지 않는다.
    @State private var changeOrigin = UUID()

    init(id: String, onSelectAction: (@MainActor (String) -> Void)? = nil) {
        self.id = id
        self.onSelectAction = onSelectAction
    }

    var body: some View {
        Group {
            if let model {
                HighlightDetailContent(model: model)
            } else {
                ProgressView()
            }
        }
        // 위 막대가 비어 있으면 어떤 화면인지 바로 안 보인다. 하단 탭과 같은 말로 둔다(QA10-07).
        .navigationTitle("문장")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let model, model.phase == .loaded {
                ToolbarItem(placement: .topBarTrailing) {
                    HighlightMenu(model: model)
                }
            }
        }
        .task {
            let model =
                self.model
                ?? HighlightDetailModel(
                    id: id,
                    detailAPI: appModel.highlightDetailAPI,
                    openHighlight: openHighlight,
                    onSelectAction: onSelectAction,
                    photoLoader: appModel.photoLoader,
                    editAPI: appModel.highlightEditAPI,
                    editMaxLength: appModel.config?.highlightEditMaxLength,
                    onChange: { [changeOrigin] in appModel.publish(.highlight($0), origin: changeOrigin) },
                    photosAPI: appModel.photosAPI,
                    onDismiss: { dismiss() }
                )
            self.model = model
            await model.onAppear()
        }
        // 스택 위나 다른 탭에서 문장, 해보기, 책을 바꾸면 이 문장의 본문, 해보기 줄, 연관 있는 문장을 다시 받는다.
        .onDataChange(origin: changeOrigin) { _ in
            if let model { Task { await model.dataDidChange() } }
        }
    }
}

/// 더 보기 메뉴. 모양은 `v2-HighlightMenu` 보드.
private struct HighlightMenu: View {
    let model: HighlightDetailModel

    var body: some View {
        Menu("더 보기", systemImage: "ellipsis") {
            ForEach(model.menuItems, id: \.self) { item in
                switch item {
                case .editText:
                    Button("문장 고치기", systemImage: "pencil") { model.startEdit() }
                case .changePage:
                    Button("쪽수 고치기", systemImage: "number") { model.startPageEdit() }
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

    var body: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .deleted:
            ContentUnavailableView(model.statusMessage ?? "", systemImage: "trash")
        case .failed:
            ContentUnavailableView {
                Label(model.statusMessage ?? "", systemImage: "exclamationmark.triangle")
            } description: {
                Text(.highlightFailedRetryLater)
            } actions: {
                Button(String(localized: .highlightRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        List {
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
        .alert(model.pageError ?? "", isPresented: $model.isPageErrorPresented) {
            Button(String(localized: .highlightDismiss), role: .cancel) {}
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
        .alert(model.deleteError ?? "", isPresented: $model.isDeleteErrorPresented) {
            Button(String(localized: .highlightDismiss), role: .cancel) {}
        }
        .sheet(isPresented: $model.isEditSheetPresented) {
            HighlightEditSheet(model: model)
        }
        .fullScreenCover(isPresented: $model.isPhotoViewerPresented) {
            PhotoViewer(model: model)
        }
    }

    private var bookLine: some View {
        HStack(spacing: DSSpacing.s3) {
            if model.hasPhoto {
                PhotoThumbnail(state: model.photoState)
                    .task { await model.loadThumbnail() }
            }
            // 출처와 날짜는 한 줄, 날짜가 오른쪽(QA13-08).
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                if let source = model.sourceLine {
                    Text(source).font(.subheadline.weight(.semibold))
                }
                Spacer(minLength: DSSpacing.s2)
                if let date = model.dateLine {
                    Text(date)
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                        // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                        .layoutPriority(1)
                }
            }
            if model.hasPhoto {
                Text(.highlightPhotoOriginal)
                    .font(.footnote)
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
                        VStack(alignment: .leading, spacing: DSSpacing.s1) {
                            Text(item.text)
                                .sentenceStyle(.sentenceMuted)
                                .foregroundStyle(DSColor.ink)
                            Text(item.source)
                                .font(.footnote)
                                .foregroundStyle(DSColor.inkSecondary)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func actionRow(_ action: HighlightDetailModel.ActionRow) -> some View {
        let label = Label {
            Text(action.content).foregroundStyle(DSColor.ink)
        } icon: {
            DSCheckMark(isOn: action.isDone, font: nil)
        }
        if model.canSelectAction {
            Button {
                model.selectAction(id: action.id)
            } label: {
                label
            }
        } else {
            label
        }
    }
}
