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
        .task { if model.phase == .loading { await model.load() } }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            DSLoadingState()
        case .deleted:
            DSEmptyState(title: model.statusMessage ?? "", systemImage: "trash") {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
                    .dsPrimary()
            }
        case .failed:
            LoadFailedState(
                title: model.statusMessage ?? "",
                secondary: DSPartAction(title: String(localized: .reviewCardDismiss)) { model.close() }
            ) { Task { await model.retry() } }
        case .loaded:
            loaded
        }
    }

    private var loaded: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DSSpacing.s4) {
                if let quoted = model.quotedText {
                    Text(quoted)
                        .sentenceStyle(SentenceLength.tier(quoted).style)
                        .textSelection(.enabled)
                }
                // 출처와 날짜는 한 줄, 날짜가 오른쪽(QA13-08).
                HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                    if let source = model.sourceLine {
                        Text(source).dsTextStyle(.meta)
                    }
                    Spacer(minLength: DSSpacing.s2)
                    if let date = model.eatenLine {
                        Text(date)
                            .dsTextStyle(.meta)
                            .foregroundStyle(DSColor.inkSecondary)
                            // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                            .layoutPriority(1)
                    }
                }
                if let similar = model.similar {
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        Text(.reviewCardSimilar)
                            .dsTextStyle(.sectionTitle)
                            .foregroundStyle(DSColor.inkSecondary)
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
                            .contentShape(Rectangle())
                        }
                    }
                }
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // 아래에 하나뿐인 주요 버튼은 가로를 채우고(QA6-05), 바 배경 없이 가장자리 효과로 흐린다(QA8-02).
        .dsBottomBar {
            Button(String(localized: .reviewCardDismiss)) { model.close() }
                .dsPrimary(fullWidth: true)
        }
    }
}
