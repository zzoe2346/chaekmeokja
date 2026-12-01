import APIClient
import DesignSystem
import SwiftUI

extension EnvironmentValues {
    /// S18의 삭제가 204를 받았을 때. 스택을 가진 앞 화면이 넣는다(상세를 닫고 실행 취소 띠를 띄운다).
    @Entry var actionDeleted: @MainActor (String) -> Void = { _ in }
}

/// 해보기 상세(S18). 모양은 `v2-ActionDetail`, `v2-ActionDetailDeleted` 보드.
struct ActionDetailView: View {
    let id: String
    @Environment(AppModel.self) private var appModel
    @Environment(DataStore.self) private var dataStore
    @Environment(\.openHighlight) private var openRoute
    @Environment(\.actionDeleted) private var actionDeleted

    var body: some View {
        // 모델을 첫 그림 전에 만든다. 목록이 이미 받은 해보기면 밀려 들어오는 첫 장면부터 내용이 보인다(SEO-212).
        ActionDetailScreen {
            ActionDetailModel(
                id: id,
                store: dataStore,
                contentMaxLength: appModel.config?.actionContentMaxLength,
                openRoute: openRoute,
                onDeleted: actionDeleted
            )
        }
    }
}

/// 모델을 쥔 화면. 처음 보일 때 한 번 만든 모델만 남는다.
private struct ActionDetailScreen: View {
    @State private var model: ActionDetailModel

    init(makeModel: () -> ActionDetailModel) {
        _model = State(initialValue: makeModel())
    }

    var body: some View {
        ActionDetailContent(model: model)
            // 불러오는 중, 실패, 내용 사이를 흐려지며 바꾼다. 다른 화면으로 가는 것이 아니라 같은 화면 안 단계다(SEO-209).
            .dsPhaseTransition(model.phase)
            .navigationTitle(String(localized: .actionDetailTitle))
            .navigationBarTitleDisplayMode(.inline)
            .task { await model.onAppear() }
            #if DEBUG
                .screenFailingAction(when: model.phase == .loaded) { await model.delete() }
            #endif
    }
}

private struct ActionDetailContent: View {
    @Bindable var model: ActionDetailModel
    @State private var isConfirmingDelete = false

    var body: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .notFound:
            // 버튼 없이 뒤로 가기로 나간다(SEO-230).
            DSEmptyState(title: model.notFoundMessage ?? "", systemImage: "trash")
        case .failed:
            LoadFailedState(title: String(localized: .actionDetailLoadFailed)) { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s5) {
                // 지우기 실패는 알림창이 아니라 내용 맨 위 한 줄(SEO-230).
                if let error = model.deleteError {
                    DSInlineError(error)
                }
                // 해볼 것·해본 것은 카드 안 녹색 글자가 아니라 카드 밖 소제목(SEO-252).
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    DSSectionHeader(model.header)
                        // 카드 안쪽 글자와 같은 선(QA4-10).
                        .padding(.horizontal, DSSpacing.s4)
                    actionCard
                }
                sources
            }
            .padding(DSSpacing.s4)
        }
        .background(DSColor.bg)
        // 바 배경을 깔지 않고 iOS 26 스크롤 가장자리 효과로 밑을 지나는 글자를 흐린다(Liquid Glass, QA8-02).
        .dsBottomBar { buttons }
        .toolbar {
            // 고치기와 지우기는 더 보기 메뉴로(HIG Menus, QA8-01). 문장 상세(S13)와 같은 자리.
            ToolbarItem(placement: .topBarTrailing) {
                Menu(String(localized: .actionDetailMore), systemImage: "ellipsis") {
                    Button(String(localized: .actionDetailEdit), systemImage: "pencil") { model.startEditing() }
                    Button(String(localized: .actionDetailDelete), systemImage: "trash", role: .destructive) {
                        isConfirmingDelete = true
                    }
                }
                .disabled(!model.isMenuEnabled)
            }
        }
        .sheet(
            isPresented: Binding(
                get: { model.isEditing },
                set: { isPresented in if !isPresented { model.cancelEditing() } }
            )
        ) {
            ActionDetailEditSheet(model: model)
        }
        // 무언가 사라지는 확인은 가운데 알림창.
        .alert(String(localized: .actionDetailDeleteTitle), isPresented: $isConfirmingDelete) {
            Button(String(localized: .actionDetailDeleteCancel), role: .cancel) {}
            Button(String(localized: .actionDetailDeleteConfirm), role: .destructive) { Task { await model.delete() } }
        } message: {
            Text(.actionDetailDeleteBody)
        }
    }

    private var actionCard: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(model.content)
                .dsTextStyle(.screenTitle)
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(model.dateText)
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(DSSpacing.s5)
        .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            DSSectionHeader(String(localized: .actionDetailSourcesTitle))
                // 카드 안쪽 글자와 같은 선(QA4-10).
                .padding(.horizontal, DSSpacing.s4)
            ForEach(model.sourceCards) { card in
                Button {
                    model.selectSource(at: card.id)
                } label: {
                    sourceCard(card)
                }
                .buttonStyle(.plain)
                .disabled(!card.isSelectable)
            }
        }
    }

    /// 출처 문장은 문장 상세와 같은 `SentenceCard(.standalone)` 모양, 따옴표는 끈다(SEO-233).
    /// 지운 문장 안내는 문장이 아니라 시스템 글꼴 한 줄(QA4-04).
    @ViewBuilder
    private func sourceCard(_ card: ActionDetailModel.SourceCard) -> some View {
        if card.isDeleted {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(card.text)
                    .foregroundStyle(DSColor.inkTertiary)
                Text(card.label)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkTertiary)
            }
            .padding(.vertical, DSSpacing.s3)
            .padding(.horizontal, DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
        } else {
            SentenceCard(
                text: card.text, source: card.label, timeText: "", placement: .standalone, showAllTitle: nil,
                quoted: false
            )
            .overlay(alignment: .trailing) {
                if card.isSelectable {
                    Image(systemName: "chevron.right")
                        .foregroundStyle(DSColor.inkTertiary)
                        .padding(.trailing, DSSpacing.s4)
                        .accessibilityHidden(true)
                }
            }
        }
    }

    /// 아래 버튼 자리(`DSBottomBar`) 안의 것. 여백과 간격은 바가 정한다.
    @ViewBuilder
    private var buttons: some View {
        if let error = model.statusError {
            DSInlineError(error, alignment: .center)
        }
        Button(model.statusButtonTitle) { Task { await model.toggleStatus() } }
            .dsPrimary(fullWidth: true)
            .disabled(!model.isStatusButtonEnabled)
            // "해봤어요"가 받아들여지면 해보기 줄 체크와 같은 success 햅틱(SEO-228).
            .sensoryFeedback(.success, trigger: model.successFeedbackCount)
    }
}
