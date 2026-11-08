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
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("닫기", systemImage: "xmark") { model.close() }
                    }
                }
                .navigationDestination(for: HighlightRoute.self) { route in
                    HighlightDetailView(id: route.highlightId)
                }
        }
        .environment(\.openHighlight) { model.path.append($0) }
        .task { if model.phase == .loading { await model.load() } }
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
                Button("확인") { model.close() }
                    .dsPrimary()
            }
        case .failed:
            ContentUnavailableView {
                Label(model.statusMessage ?? "", systemImage: "exclamationmark.triangle")
            } actions: {
                Button("다시 해 보기") { Task { await model.retry() } }
                    .dsPrimary()
                Button("확인") { model.close() }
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
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    if let source = model.sourceLine {
                        Text(source).font(.subheadline.weight(.semibold))
                    }
                    if let eaten = model.eatenLine {
                        Text(eaten)
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                }
                if let similar = model.similar {
                    VStack(alignment: .leading, spacing: DSSpacing.s2) {
                        Text("연관 있는 문장")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(DSColor.inkSecondary)
                        Button {
                            model.selectSimilar()
                        } label: {
                            Text(similar.text)
                                .sentenceStyle(.sentenceMuted)
                                .foregroundStyle(DSColor.ink)
                                .multilineTextAlignment(.leading)
                        }
                    }
                }
            }
            .padding(DSSpacing.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button("확인") { model.close() }
                .dsPrimary()
                .padding(DSSpacing.s4)
        }
    }
}
