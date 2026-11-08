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
                    onChange: { appModel.publish($0) },
                    photosAPI: appModel.photosAPI,
                    onDismiss: { dismiss() }
                )
            self.model = model
            await model.onAppear()
        }
    }
}

/// 더 보기 메뉴. 모양은 `v2-HighlightMenu` 보드.
private struct HighlightMenu: View {
    let model: HighlightDetailModel

    var body: some View {
        Menu {
            ForEach(model.menuItems, id: \.self) { item in
                switch item {
                case .changePage:
                    Button("쪽수 고치기", systemImage: "number") { model.startPageEdit() }
                case .delete:
                    Button("문장 지우기", systemImage: "trash", role: .destructive) { model.startDelete() }
                }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .accessibilityLabel("더 보기")
        }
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
                Text("잠시 뒤에 다시 해 주세요")
            } actions: {
                Button("다시 해 보기") { Task { await model.retry() } }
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
                    Button("직접 고치기", systemImage: "pencil") { model.startEdit() }
                    Button("AI로 고치기", systemImage: "sparkles") { Task { await model.startAIFix() } }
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
        .alert("쪽수 고치기", isPresented: $model.isPageAlertPresented) {
            TextField("쪽수", text: $model.pageText)
                .keyboardType(.numberPad)
            Button("취소", role: .cancel) {}
            Button("저장") { Task { await model.savePage() } }
        }
        .alert(model.pageError ?? "", isPresented: $model.isPageErrorPresented) {
            Button("확인", role: .cancel) {}
        }
        .alert(HighlightDetailModel.deleteConfirmTitle, isPresented: $model.isDeleteConfirmPresented) {
            Button("취소", role: .cancel) { model.cancelDelete() }
            Button("지우기", role: .destructive) { Task { await model.confirmDelete() } }
                .disabled(model.isDeleting)
        } message: {
            Text(HighlightDetailModel.deleteConfirmMessage)
        }
        .alert(model.deleteError ?? "", isPresented: $model.isDeleteErrorPresented) {
            Button("확인", role: .cancel) {}
        }
        .sheet(isPresented: $model.isEditSheetPresented) {
            HighlightEditSheet(model: model)
        }
        .sheet(isPresented: $model.isAIFixSheetPresented, onDismiss: { model.cancelAIFix() }) {
            AIFixSheet(model: model)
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
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                if let title = model.bookTitle {
                    Text(title).font(.subheadline.weight(.semibold))
                }
                if let line = model.dateLine {
                    Text(line)
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer()
            if model.hasPhoto {
                Text("원본")
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private var sections: some View {
        if !model.actions.isEmpty {
            Section("이 문장에서 나온 해보기") {
                ForEach(model.actions) { action in
                    actionRow(action)
                }
            }
        }
        if !model.similar.isEmpty {
            Section("연관 있는 문장") {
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
            Image(systemName: action.isDone ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(action.isDone ? AnyShapeStyle(.tint) : AnyShapeStyle(DSColor.inkTertiary))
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
