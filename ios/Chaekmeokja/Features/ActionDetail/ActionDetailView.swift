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
                // 해볼 것·해본 것은 카드 안 맨 위 소제목(`DSCardTitle`).
                actionCard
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
            DSCardTitle(model.header)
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

    /// 나온 문장. 흰 카드 하나에 소제목과 문장 줄들을 담는다. 홈·책 상세의 카드와 같은 모양.
    private var sources: some View {
        VStack(alignment: .leading, spacing: 0) {
            DSCardTitle(String(localized: .actionDetailSourcesTitle))
                .padding(.horizontal, DSSpacing.s4)
                .padding(.top, DSSpacing.s4)
            ForEach(Array(model.sourceCards.enumerated()), id: \.element.id) { index, card in
                if index > 0 { Divider().padding(.leading, DSSpacing.s4) }
                Button {
                    model.selectSource(at: card.id)
                } label: {
                    sourceRow(card)
                        .padding(DSSpacing.s4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(!card.isSelectable)
            }
        }
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    /// 출처 문장 한 줄. 문장은 본명조 `SentenceRow`, 따옴표 없음. 지운 문장 안내는 시스템 글꼴 한 줄(QA4-04).
    @ViewBuilder
    private func sourceRow(_ card: ActionDetailModel.SourceCard) -> some View {
        if card.isDeleted {
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(card.text)
                    .foregroundStyle(DSColor.inkTertiary)
                Text(card.label)
                    .dsTextStyle(.meta)
                    .foregroundStyle(DSColor.inkTertiary)
            }
        } else {
            HStack(spacing: DSSpacing.s3) {
                SentenceRow(text: card.text, source: card.label, lineLimit: nil)
                if card.isSelectable { DSChevron() }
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
