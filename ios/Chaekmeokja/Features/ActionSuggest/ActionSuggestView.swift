import DesignSystem
import SwiftUI

/// 해보기 제안(S10, `v2-Action`, `v2-ActionUnavailable`, `v2-ActionRegenUsed`).
struct ActionSuggestView: View {
    @State private var model: ActionSuggestModel

    init(model: ActionSuggestModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text(ActionSuggestModel.title)
                        .font(.title2.bold())
                        .padding(.horizontal, DSSpacing.s1)
                        .padding(.top, DSSpacing.s3)
                    content
                }
            }
            bottom
        }
        .padding(.horizontal, DSSpacing.s4)
        .background(DSColor.bg)
        .task { await model.onAppear() }
        .sheet(
            isPresented: Binding(
                get: { model.editingCardId != nil }, set: { if !$0 { model.cancelEdit() } })
        ) {
            ActionEditSheet(model: model)
        }
    }

    private var header: some View {
        HStack {
            Button {
                model.close()
            } label: {
                Image(systemName: "xmark")
                    .frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
            }
            .dsGlass()
            .accessibilityLabel("닫기")
            Spacer()
            Text(model.headerText ?? "")
                .font(.subheadline)
                .foregroundStyle(DSColor.inkSecondary)
            Spacer()
            Color.clear.frame(width: DSSpacing.tapMin, height: DSSpacing.tapMin)
        }
        .padding(.top, DSSpacing.s2)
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
                    .buttonStyle(.borderedProminent)
                    .tint(DSColor.action)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DSSpacing.s4)
        .background(DSColor.warningTint, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .accessibilityElement(children: .contain)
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
            VStack(spacing: DSSpacing.s2) {
                Button(model.saveTitle) { Task { await model.save() } }
                    .dsPrimary()
                    .disabled(!model.isSaveEnabled)
                HStack(spacing: DSSpacing.s2) {
                    Button("다시 제안받기") { Task { await model.regenerate() } }
                        .dsSecondary()
                        .disabled(!model.isRegenerateEnabled)
                    Button("넘기기") { Task { await model.skip() } }
                        .dsSecondary()
                        .disabled(model.isBusy)
                }
                Text(model.regenerationText)
                    .font(.caption)
                    .foregroundStyle(DSColor.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(.bottom, DSSpacing.s6)
        } else if model.phase == .unavailable {
            Button("넘기기") { Task { await model.skip() } }
                .dsSecondary()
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
                    Text("“\(text)”").font(.footnote).foregroundStyle(DSColor.inkSecondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
