import DesignSystem
import SwiftUI

/// 복습 카드(S16). 모양은 `v2-ReviewCard` 보드.
struct ReviewCardView: View {
    @Bindable var model: ReviewCardModel

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                // 불러오는 중, 지움, 실패, 카드 사이를 흐려지며 바꾼다. 같은 화면 안 단계다(SEO-209).
                .dsPhaseTransition(model.phase)
                .navigationTitle(model.header)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { model.close() }
                            .accessibilityLabel(String(localized: .reviewCardDismiss))
                    }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path)
        // 시트 바탕은 종이색. 흰 바탕이면 흰 카드가 묻힌다(SEO-256).
        .presentationBackground(DSColor.bg)
        .task { if model.phase == .loading { await model.load() } }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .deleted:
            // 시트 안이라 버튼 없이 위 막대 ✕로 닫는다(SEO-233).
            DSEmptyState(title: model.statusMessage ?? "", systemImage: "trash")
        case .failed:
            LoadFailedState(title: model.statusMessage ?? "") { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    /// 문장 카드 → 그때 남긴 감상 → 이 문장에서 나온 해보기 → 연관 있는 문장. 아래 "닫기" 버튼은 없다(SEO-233).
    private var loaded: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s5) {
                if let detail = model.detail {
                    // 오늘의 문장은 따옴표를 켠다. 출처 왼쪽, 날짜 오른쪽(QA13-08).
                    SentenceCard(
                        text: detail.text, source: model.sourceLine, timeText: model.eatenLine ?? "",
                        placement: .standalone, showAllTitle: nil, quoted: true
                    )
                    .textSelection(.enabled)
                }
                FeelingSummary(
                    title: String(localized: .feelingSectionTitle),
                    editTitle: String(localized: .reviewCardFeelingEdit),
                    emptyTitle: String(localized: .reviewCardFeelingLeaveRow),
                    content: model.feelingSummary,
                    onEdit: { model.editFeeling() }
                )
                if !model.actions.isEmpty {
                    actionsSection
                }
                if let similar = model.similar {
                    similarSection(similar)
                }
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 문장 상세와 같은 줄(`DSActionRow`). 원은 보기 전용, 줄을 누르면 해보기 상세(S18).
    private var actionsSection: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            sectionTitle(model.actionsTitle)
            VStack(spacing: 0) {
                ForEach(model.actions) { action in
                    DSActionRow(
                        title: action.content,
                        isDone: action.isDone,
                        copy: .init(
                            markDone: String(localized: .actionListMarkDone),
                            markedDone: String(localized: .actionListMarkedDone)),
                        onOpen: { model.selectAction(id: action.id) }
                    )
                    .padding(.horizontal, DSSpacing.s4)
                    if action.id != model.actions.last?.id {
                        Divider().padding(.leading, DSSpacing.s4)
                    }
                }
            }
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
        }
    }

    private func similarSection(_ similar: ReviewCardModel.SimilarRow) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            sectionTitle(String(localized: .reviewCardSimilar))
            Button {
                model.selectSimilar()
            } label: {
                // 어디서 왔는지와 누르면 열린다는 것을 보인다(QA13-21). 따옴표는 위 문장에만.
                HStack(spacing: DSSpacing.s3) {
                    SentenceRow(text: similar.text, source: similar.source, lineLimit: nil)
                    Image(systemName: "chevron.right")
                        .dsTextStyle(.sectionTitle)
                        .foregroundStyle(DSColor.inkTertiary)
                        .accessibilityHidden(true)
                }
                .padding(DSSpacing.s4)
                .contentShape(Rectangle())
            }
            // 연관 있는 문장도 카드 안에(SEO-252). 위 감상·해보기 카드와 같은 바탕.
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
        }
    }

    /// 해보기, 연관 있는 문장 소제목. 다른 내용 화면과 같은 소제목 부품(SEO-252).
    /// 소제목은 카드 안 글자 선(`s4`)에 맞춘다(SEO-252, 독서 끝·문장 상세와 같은 들여쓰기).
    private func sectionTitle(_ title: String) -> some View {
        DSSectionHeader(title)
            .padding(.horizontal, DSSpacing.s4)
    }
}
