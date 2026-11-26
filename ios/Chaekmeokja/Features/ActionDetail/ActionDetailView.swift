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
    @Environment(\.openHighlight) private var openRoute
    @Environment(\.actionDeleted) private var actionDeleted
    @State private var model: ActionDetailModel?

    var body: some View {
        Group {
            if let model {
                ActionDetailContent(model: model)
            } else {
                ProgressView()
            }
        }
        .navigationTitle(String(localized: .actionDetailTitle))
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model =
                self.model
                ?? ActionDetailModel(
                    id: id,
                    store: appModel.dataStore,
                    contentMaxLength: appModel.config?.actionContentMaxLength,
                    openRoute: openRoute,
                    onDeleted: actionDeleted
                )
            self.model = model
            await model.onAppear()
        }
    }
}

private struct ActionDetailContent: View {
    @Bindable var model: ActionDetailModel
    @Environment(\.dismiss) private var dismiss
    @State private var isConfirmingDelete = false

    var body: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .notFound:
            ContentUnavailableView {
                Label(model.notFoundMessage ?? "", systemImage: "questionmark.circle")
            } actions: {
                Button(String(localized: .actionDetailBack)) { dismiss() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label(String(localized: .actionDetailLoadFailed), systemImage: "exclamationmark.triangle")
            } description: {
                Text(.actionDetailRetryLater)
            } actions: {
                Button(String(localized: .actionDetailRetry)) { Task { await model.retry() } }
                    .dsPrimary()
            }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s5) {
                actionCard
                sources
            }
            .padding(DSSpacing.s4)
        }
        .background(DSColor.bg)
        // 바 배경을 깔지 않고 iOS 26 스크롤 가장자리 효과로 밑을 지나는 글자를 흐린다(Liquid Glass, QA8-02).
        .safeAreaBar(edge: .bottom) { buttons }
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
            Text(model.header)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.brand)
            Text(model.content)
                .font(.title2.weight(.bold))
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(model.dateText)
                .font(.footnote)
                .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(DSSpacing.s5)
        .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            Text(.actionDetailSourcesTitle)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.inkSecondary)
                // 카드 안쪽 글자와 같은 선(QA4-10).
                .padding(.horizontal, DSSpacing.s4)
            ForEach(model.sourceCards) { card in
                Button {
                    model.selectSource(at: card.id)
                } label: {
                    HStack(spacing: DSSpacing.s3) {
                        VStack(alignment: .leading, spacing: DSSpacing.s1) {
                            // 문장 본문은 본명조, 지운 문장 안내는 시스템 글꼴(QA4-04).
                            Group {
                                if card.isDeleted {
                                    Text(card.text).font(.body)
                                } else {
                                    Text(card.text).sentenceStyle(.sentence)
                                }
                            }
                            .foregroundStyle(card.isDeleted ? DSColor.inkTertiary : DSColor.ink)
                            .multilineTextAlignment(.leading)
                            Text(card.label)
                                .font(.caption)
                                .foregroundStyle(DSColor.inkTertiary)
                        }
                        Spacer()
                        if card.isSelectable {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(DSColor.inkTertiary)
                        }
                    }
                    .padding(.vertical, DSSpacing.s3)
                    .padding(.horizontal, DSSpacing.s4)
                    .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                }
                .buttonStyle(.plain)
                .disabled(!card.isSelectable)
            }
        }
    }

    /// 아래 버튼. 배경 없이 다른 화면의 아래 버튼과 같은 모양.
    private var buttons: some View {
        VStack(spacing: DSSpacing.s2) {
            if let error = model.statusError ?? model.deleteError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(DSColor.warning)
            }
            Button(model.statusButtonTitle) { Task { await model.toggleStatus() } }
                .dsPrimary(fullWidth: true)
                .disabled(!model.isStatusButtonEnabled)
        }
        .padding(DSSpacing.s4)
    }
}
