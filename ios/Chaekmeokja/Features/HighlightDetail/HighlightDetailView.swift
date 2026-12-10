import APIClient
import DesignSystem
import SwiftUI

extension EnvironmentValues {
    /// 문장 상세를 쌓는 곳. 스택을 가진 화면(문장 탭, 서재, 복습 카드)이 넣는다.
    @Entry var openHighlight: @MainActor (HighlightRoute) -> Void = { _ in }
}

/// 문장 상세(S13). 모양은 `v2-HighlightDetail`, `v2-HighlightMenu` 보드.
///
/// 다른 폴더가 `HighlightDetailView(id:)`로 연다.
struct HighlightDetailView: View {
    /// 어디서 여나. 오늘의 문장 시트는 같은 내용에 제목과 따옴표만 다르다.
    enum Presentation: Equatable {
        case standard
        /// 오늘의 문장 시트. 위 막대 제목을 바꾸고 문장에 따옴표를 켠다.
        case today(title: String)
    }

    let id: String
    let presentation: Presentation
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @Environment(\.openHighlight) private var openHighlight
    @Environment(\.dismiss) private var dismiss

    init(id: String, presentation: Presentation = .standard) {
        self.id = id
        self.presentation = presentation
    }

    var body: some View {
        // 모델을 첫 그림 전에 만든다. 앞서 받은 문장이면 밀려 들어오는 첫 장면부터 본문이 보인다(SEO-212).
        HighlightDetailScreen(presentation: presentation) {
            HighlightDetailModel(
                id: id,
                store: dataStore,
                openHighlight: openHighlight,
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
    let presentation: HighlightDetailView.Presentation
    @State private var model: HighlightDetailModel

    init(presentation: HighlightDetailView.Presentation, makeModel: () -> HighlightDetailModel) {
        self.presentation = presentation
        _model = State(initialValue: makeModel())
    }

    private var title: String {
        switch presentation {
        case .standard: String(localized: .highlightNavigationTitle)
        case .today(let title): title
        }
    }

    var body: some View {
        HighlightDetailContent(model: model, quoted: presentation != .standard)
            // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다(SEO-209).
            .dsPhaseTransition(model.phase)
            // 위 막대가 비어 있으면 어떤 화면인지 바로 안 보인다. 하단 탭과 같은 말로 둔다(QA10-07).
            .navigationTitle(title)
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
                .screenStartsEdit(when: model.phase == .loaded) { model.startEdit() }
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
    /// 오늘의 문장은 문장에 따옴표를 켠다.
    let quoted: Bool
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
            // 지우기 실패는 알림창이 아니라 내용 맨 위 한 줄(SEO-230). 쪽수 저장 실패는 고치기 시트의 쪽수 줄 아래(SEO-233).
            if let error = model.deleteError {
                Section {
                    DSInlineError(error)
                }
            }
            if let detail = model.detail {
                Section {
                    // 문장, 출처, 날짜를 한 카드에(SEO-252). 문장 상세는 따옴표를 끄고 오늘의 문장만 켠다(SEO-233).
                    SentenceCard(
                        text: detail.text, source: model.sourceLine, timeText: model.dateLine ?? "",
                        placement: .standalone, showAllTitle: nil, quoted: quoted
                    )
                    .textSelection(.enabled)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                // 원본 줄은 문장 카드에 붙이지 않고 따로 한 카드로 둔다(붙이면 두 모양이 어색하게 이어진다).
                if model.hasPhoto {
                    Section {
                        Button {
                            Task { await model.openPhoto() }
                        } label: {
                            photoRow
                        }
                        .foregroundStyle(DSColor.ink)
                    }
                }
                FeelingSection(editor: model.feelingEditor)
            }
            sections
        }
        .dsListBackground()
        // 지우기 실패 줄이 튀지 않게.
        .dsAnimation(value: model.deleteError)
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

    /// 사진이 있을 때만 보이는 원본 줄. 썸네일을 누르면 사진이 커진다(SEO-210).
    private var photoRow: some View {
        HStack(spacing: DSSpacing.s3) {
            PhotoThumbnail(state: model.photoState)
                .dsZoomSource(id: model.id, in: photoZoom)
                .task { await model.loadThumbnail() }
            Text(.highlightPhotoOriginal)
                .dsTextStyle(.body)
            Spacer(minLength: DSSpacing.s2)
            DSChevron()
        }
    }

    @ViewBuilder
    private var sections: some View {
        if !model.similar.isEmpty {
            Section {
                DSCardTitle(String(localized: .highlightSectionSimilar))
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
}
