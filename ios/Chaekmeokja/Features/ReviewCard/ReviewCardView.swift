import DesignSystem
import SwiftUI

/// 복습 카드(S16). 모양은 `v2-ReviewCard` 보드.
struct ReviewCardView: View {
    @Bindable var model: ReviewCardModel

    var body: some View {
        NavigationStack(path: $model.path) {
            content
                .navigationTitle(model.header)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { model.close() }
                            .accessibilityLabel("닫기")
                    }
                }
                .appRouteDestinations()
        }
        .appRouteEnvironment(path: $model.path)
        .task { if model.phase == .loading { await model.load() } }
        // 카드 안에서 연 S13이나 다른 탭에서 문장, 책을 바꾸면 카드 문장과 연관 있는 문장을 다시 받는다.
        .onDataChange { change in
            guard !change.isAction else { return }
            Task { await model.dataDidChange() }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case .deleted:
            ContentUnavailableView {
                Label(model.statusMessage ?? "", systemImage: "trash")
            } actions: {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label(model.statusMessage ?? "", systemImage: "exclamationmark.triangle")
            } actions: {
                Button(String(localized: .reviewCardRetry)) { Task { await model.retry() } }
                    .dsPrimary()
                Button(String(localized: .reviewCardDismiss)) { model.close() }
            }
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
                        Text(source).font(.subheadline.weight(.semibold))
                    }
                    Spacer(minLength: DSSpacing.s2)
                    if let date = model.eatenLine {
                        Text(date)
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                            // 긴 책 제목이 먼저 줄고 날짜는 접히지 않는다.
                            .layoutPriority(1)
                    }
                }
                if let similar = model.similar {
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        Text(.reviewCardSimilar)
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.inkSecondary)
                        Button {
                            model.selectSimilar()
                        } label: {
                            // 어디서 왔는지와 누르면 열린다는 것을 보인다(QA13-21). 따옴표는 위 문장에만.
                            HStack(spacing: DSSpacing.s3) {
                                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                                    Text(similar.text)
                                        .sentenceStyle(.sentenceMuted)
                                        .foregroundStyle(DSColor.ink)
                                        .multilineTextAlignment(.leading)
                                    Text(similar.source)
                                        .font(.caption)
                                        .foregroundStyle(DSColor.inkTertiary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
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
        .safeAreaBar(edge: .bottom) {
            Button(String(localized: .reviewCardDismiss)) { model.close() }
                .dsPrimary(fullWidth: true)
                .padding(DSSpacing.s4)
        }
    }
}
