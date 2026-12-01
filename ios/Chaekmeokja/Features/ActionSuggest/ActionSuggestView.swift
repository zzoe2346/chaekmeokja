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
                    Text(model.screenTitle)
                        .dsTextStyle(.screenTitle)
                        .padding(.horizontal, DSSpacing.s1)
                        .padding(.top, DSSpacing.s3)
                    content
                }
                // 폭을 화면에 고정한다. 없으면 만드는 중(좁은 한 줄)에서 제안 카드로 바뀔 때
                // 묶음 폭이 애니메이션으로 커지며 카드 글자가 다시 줄바꿈된다(QA10-02).
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, DSSpacing.s4)
            }
            // 아래 버튼 자리(`DSBottomBar`). 바 배경을 깔지 않고 스크롤 가장자리 효과로 밑을 지나는 카드를 흐린다(QA8-02, QA10-03).
            .dsBottomBar { bottom }
            .dsPhaseTransition(model.phase)
            .background(DSColor.bg)
            .navigationTitle(String(localized: .actionSuggestNavigationTitle))
            .navigationSubtitle(model.headerText ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { model.close() }
                        .accessibilityLabel(String(localized: .actionSuggestClose))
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
        case .loading, .inProgress:
            making
        case .proposed:
            Text(.actionSuggestPickGuide)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.brand)
                .padding(.horizontal, DSSpacing.s1)
            ForEach(model.cards) { card in
                // 머리말은 두지 않는다. 화면 제목과 안내 줄이 같은 말을 한다.
                ActionCard(
                    header: nil,
                    phrase: card.content,
                    sourceSentences: card.sourceTexts,
                    isSelected: card.isSelected,
                    copy: ActionCard.Copy(
                        edit: String(localized: .actionSuggestEditTitle),
                        selected: String(localized: .actionSuggestCardSelected),
                        unselected: String(localized: .actionSuggestCardUnselected)),
                    onToggle: { model.toggle(card.id) },
                    onEdit: { model.startEdit(card.id) }
                )
                .disabled(model.isBusy)
            }
        case .failed, .unavailable:
            statusCard
        }
    }

    /// 만드는 중(SEO-232): 돌림표 한 줄과 제안 자리 카드. 409 `SUGGESTION_IN_PROGRESS`는 저절로 다시 부르지 않아 "다시 해 보기"를 둔다.
    @ViewBuilder
    private var making: some View {
        HStack(spacing: DSSpacing.s2) {
            ProgressView()
            Text(model.statusTitle ?? "")
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
        }
        .padding(.horizontal, DSSpacing.s1)
        .padding(.vertical, DSSpacing.s2)
        .accessibilityElement(children: .combine)
        ForEach(0..<model.placeholderCardCount, id: \.self) { _ in
            RoundedRectangle(cornerRadius: DSRadius.md)
                .fill(DSColor.surfaceSunken)
                // 한 줄 문구와 출처 한 줄인 카드 높이쯤(76pt).
                .frame(height: DSSpacing.tapMin + DSSpacing.s8)
                .accessibilityHidden(true)
        }
        if model.phase == .inProgress {
            Button(ErrorText.retry) { Task { await model.retry() } }
                .dsSecondary()
                .frame(maxWidth: .infinity)
                .padding(.top, DSSpacing.s2)
        }
    }

    private var statusCard: some View {
        DSWarningBox(size: .regular) {
            statusCardContent
        }
        .accessibilityElement(children: .contain)
    }

    private var statusCardContent: some View {
        HStack(alignment: .top, spacing: DSSpacing.s3) {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(DSColor.warning)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Text(model.statusTitle ?? "").dsTextStyle(.itemTitle)
                if let detail = model.statusDetail {
                    Text(detail).dsTextStyle(.body).foregroundStyle(DSColor.inkSecondary)
                }
                Button(ErrorText.retry) { Task { await model.retry() } }
                    .dsSecondary()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var regenerationCaption: some View {
        Text(model.regenerationText)
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.inkSecondary)
    }

    @ViewBuilder
    private var bottom: some View {
        if let banner = model.banner {
            // 저장·다시 제안받기가 안 됐을 때. 버튼 바로 위에 한 줄로 알린다.
            DSInlineError(banner, alignment: .center)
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
                        Button(String(localized: .actionSuggestRegenerate)) { Task { await model.regenerate() } }
                            .dsText()
                            .disabled(!model.isRegenerateEnabled)
                        if model.hasRegenerationsLeft {
                            regenerationCaption
                        }
                    }
                    Spacer()
                    Button(String(localized: .actionSuggestSkip)) { Task { await model.skip() } }
                        .dsText()
                        .disabled(model.isBusy)
                }
                .fontWeight(.semibold)
                .padding(.horizontal, DSSpacing.s2)
                if !model.hasRegenerationsLeft {
                    regenerationCaption
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(maxWidth: .infinity)
        } else if model.phase == .unavailable {
            Button(String(localized: .actionSuggestSkip)) { Task { await model.skip() } }
                .dsPrimary(fullWidth: true)
        }
    }
}
