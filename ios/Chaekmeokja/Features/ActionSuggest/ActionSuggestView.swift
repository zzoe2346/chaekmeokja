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
            ForEach(model.cards) { card in
                ActionSuggestCardView(card: card)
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
        if model.phase == .unavailable {
            Button("넘기기") { Task { await model.skip() } }
                .dsSecondary()
                .padding(.bottom, DSSpacing.s6)
        }
    }
}

/// 제안 카드 하나. 문구 아래 근거 문장.
struct ActionSuggestCardView: View {
    let card: ActionSuggestModel.Card

    var body: some View {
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
        .background(
            card.isSelected ? DSColor.brandTint : DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg)
        )
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(card.isSelected ? [.isButton, .isSelected] : .isButton)
    }
}
