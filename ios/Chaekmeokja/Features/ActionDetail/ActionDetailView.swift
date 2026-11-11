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
        .navigationTitle("해보기")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            let model =
                self.model
                ?? ActionDetailModel(
                    id: id,
                    actionsAPI: appModel.actionsAPI,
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
                Button("돌아가기") { dismiss() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label("해보기를 불러오지 못했어요", systemImage: "exclamationmark.triangle")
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
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                actionCard
                sources
            }
            .padding(16)
        }
        .background(DSColor.bg)
        // 바 배경을 깔지 않고 iOS 26 스크롤 가장자리 효과로 밑을 지나는 글자를 흐린다(Liquid Glass, QA8-02).
        .safeAreaBar(edge: .bottom) { buttons }
        .toolbar {
            // 지우기는 덜 쓰고 되돌리기 어려워 더 보기 메뉴로(HIG Menus, QA8-01). 문장 상세(S13)와 같은 자리.
            ToolbarItem(placement: .topBarTrailing) {
                Menu("더 보기", systemImage: "ellipsis") {
                    Button("지우기", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                        .disabled(!model.isDeleteEnabled)
                }
            }
        }
        // 무언가 사라지는 확인은 가운데 알림창(design-system.md "확인 창").
        .alert("이 해보기를 지울까요?", isPresented: $isConfirmingDelete) {
            Button("취소", role: .cancel) {}
            Button("지우기", role: .destructive) { Task { await model.delete() } }
        } message: {
            Text("해볼 것과 해본 것 목록에서 빠져요.")
        }
    }

    @ViewBuilder
    private var actionCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.header)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.accentColor)
                Spacer()
                if !model.isEditing {
                    Text("탭해서 고치기")
                        .font(.footnote)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            if model.isEditing {
                TextField("해볼 것", text: $model.editText, axis: .vertical)
                    .font(.title2.weight(.bold))
                if let error = model.editError {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
                HStack {
                    Button("취소") { model.cancelEditing() }
                    Spacer()
                    Button("저장") { Task { await model.saveEdit() } }
                        .disabled(!model.canSaveEdit)
                        .fontWeight(.semibold)
                }
            } else {
                Text(model.content)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(DSColor.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(model.dateText)
                .font(.footnote)
                .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(20)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 20))
        .contentShape(Rectangle())
        .onTapGesture {
            if !model.isEditing { model.startEditing() }
        }
        .accessibilityHint(model.isEditing ? "" : "탭해서 고치기")
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("이 해보기가 나온 문장")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.inkSecondary)
                // 카드 안쪽 글자와 같은 선(QA4-10).
                .padding(.horizontal, 16)
            ForEach(model.sourceCards) { card in
                Button {
                    model.selectSource(at: card.id)
                } label: {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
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
                    .padding(.vertical, 12)
                    .padding(.horizontal, 16)
                    .background(DSColor.surface, in: RoundedRectangle(cornerRadius: 16))
                }
                .buttonStyle(.plain)
                .disabled(!card.isSelectable)
            }
        }
    }

    /// 아래 버튼. 배경 없이 다른 화면의 아래 버튼과 같은 모양.
    private var buttons: some View {
        VStack(spacing: 8) {
            if let error = model.statusError ?? model.deleteError {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
            Button(model.statusButtonTitle) { Task { await model.toggleStatus() } }
                .dsPrimary(fullWidth: true)
                .disabled(!model.isStatusButtonEnabled)
        }
        .padding(16)
    }
}
