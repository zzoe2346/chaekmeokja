import DesignSystem
import SwiftUI

/// 해보기 제안(S10, `v2-Action`, `v2-ActionUnavailable`, `v2-ActionRegenUsed`).
struct ActionSuggestView: View {
    @State private var model: ActionSuggestModel

    init(model: ActionSuggestModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        // 닫기는 표준 도구 막대에 둔다(H-13). 되짚어 보기(`ReviewView`)와 같은 모양.
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text(ActionSuggestModel.title)
                        .font(.title2.bold())
                        .padding(.horizontal, DSSpacing.s1)
                        .padding(.top, DSSpacing.s3)
                    content
                }
                // 폭을 화면에 고정한다. 없으면 만드는 중(좁은 한 줄)에서 제안 카드로 바뀔 때
                // 묶음 폭이 애니메이션으로 커지며 카드 글자가 다시 줄바꿈된다(QA10-02).
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s4)
            }
            // 바 배경을 깔지 않고 스크롤 가장자리 효과로 밑을 지나는 카드를 흐린다(QA8-02, QA10-03).
            .safeAreaBar(edge: .bottom) {
                VStack(spacing: DSSpacing.s2) { bottom }
                    .padding(.horizontal, DSSpacing.s4)
            }
            .animation(.smooth, value: model.phase)
            .background(DSColor.bg)
            .navigationTitle("해보기")
            .navigationSubtitle(model.headerText ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { model.close() }
                        .accessibilityLabel("닫기")
                }
            }
        }
        .task { await model.onAppear() }
        .sheet(
            isPresented: Binding(
                get: { model.editingCardId != nil }, set: { if !$0 { model.cancelEdit() } })
        ) {
            ActionEditSheet(model: model)
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            HStack(spacing: DSSpacing.s2) {
                ProgressView()
                Text(model.statusTitle ?? "")
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .padding(DSSpacing.s4)
        case .proposed:
            Text("해볼 것을 골라 주세요. 여러 개 골라도 돼요")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DSColor.brand)
                .padding(.horizontal, DSSpacing.s1)
            ForEach(model.cards) { card in
                ActionSuggestCardView(
                    card: card,
                    onToggle: { model.toggle(card.id) },
                    onEdit: { model.startEdit(card.id) }
                )
                .disabled(model.isBusy)
            }
        case .inProgress, .failed, .unavailable:
            statusCard
        }
    }

    private var statusCard: some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(DSColor.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Text(model.statusTitle ?? "").font(.headline)
                if let detail = model.statusDetail {
                    Text(detail).font(.subheadline).foregroundStyle(DSColor.inkSecondary)
                }
                Button("다시 해 보기") { Task { await model.retry() } }
                    .dsSecondary()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DSSpacing.s4)
        .background(DSColor.warningTint, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .accessibilityElement(children: .contain)
    }

    private var regenerationCaption: some View {
        Text(model.regenerationText)
            .font(.caption)
            .foregroundStyle(DSColor.inkSecondary)
    }

    @ViewBuilder
    private var bottom: some View {
        if let banner = model.banner {
            Text(banner)
                .font(.subheadline)
                .frame(maxWidth: .infinity)
                .padding(DSSpacing.s3)
                .background(DSColor.warningTint, in: RoundedRectangle(cornerRadius: DSRadius.md))
        }
        if model.phase == .proposed {
            // 주 버튼은 저장 하나. 다시 제안받기와 넘기기는 덜 쓰는 길이라 글자 버튼 한 줄(HIG Buttons, QA8-03).
            VStack(spacing: DSSpacing.s2) {
                Button(model.saveTitle) { Task { await model.save() } }
                    .dsPrimary(fullWidth: true)
                    .disabled(!model.isSaveEnabled)
                // 남은 횟수는 다시 제안받기 바로 아래 작게 붙인다. 다 쓰면 한도 안내를 아래 한 줄로(QA10-04).
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Button("다시 제안받기") { Task { await model.regenerate() } }
                            .dsText()
                            .disabled(!model.isRegenerateEnabled)
                        if model.hasRegenerationsLeft {
                            regenerationCaption
                        }
                    }
                    Spacer()
                    Button("건너뛰기") { Task { await model.skip() } }
                        .dsText()
                        .disabled(model.isBusy)
                }
                .font(.body.weight(.semibold))
                .padding(.horizontal, DSSpacing.s2)
                if !model.hasRegenerationsLeft {
                    regenerationCaption
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, DSSpacing.s6)
        } else if model.phase == .unavailable {
            Button("건너뛰기") { Task { await model.skip() } }
                .dsPrimary(fullWidth: true)
                .padding(.bottom, DSSpacing.s6)
        }
    }
}

/// 제안 카드 하나. 문구 아래 근거 문장.
struct ActionSuggestCardView: View {
    let card: ActionSuggestModel.Card
    let onToggle: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.s2) {
            Button(action: onToggle) { cardBody }
                .buttonStyle(.plain)
                .accessibilityAddTraits(card.isSelected ? [.isSelected] : [])
            Button(action: onEdit) {
                Image(systemName: "pencil")
                    .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
            }
            .accessibilityLabel("문구 고치기")
        }
        .padding(.trailing, DSSpacing.s1)
        .background(
            card.isSelected ? DSColor.brandTint : DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
    }

    private var cardBody: some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: card.isSelected ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(card.isSelected ? DSColor.brand : DSColor.inkTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                Text(card.content).font(.headline)
                ForEach(Array(card.sourceTexts.enumerated()), id: \.offset) { _, text in
                    Text("“\(text)”").sentenceStyle(.footnote).foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
