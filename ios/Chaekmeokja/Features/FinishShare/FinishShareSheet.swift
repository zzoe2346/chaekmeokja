import DesignSystem
import SwiftUI
import UIKit

/// 결산 공유 시트. 위에 미리보기(되풀이 재생), 아래 시안 고르기, 문장이 2개 이상이면 "소개할 문장" 고르기,
/// 맨 아래 "공유하기"(누르면 영상을 만들고 iOS 공유 시트를 연다). 결산 화면과 개발 도구가 같이 쓴다.
struct FinishShareSheet: View {
    @Bindable var model: FinishShareModel
    let onClose: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DSSpacing.s5) {
                    FinishShareLoop(card: model.card, cover: model.cover)
                        .frame(width: Self.previewWidth)
                        .clipShape(.rect(cornerRadius: DSRadius.lg))
                        .dsShadow(DSShadow.cover)
                        .frame(maxWidth: .infinity)
                    stylePicker
                    if model.showsQuotePicker { quotePicker }
                }
                .padding(.vertical, DSSpacing.s4)
            }
            .background(DSColor.bg)
            // 진행 막대와 안내 줄이 나타나고 사라질 때 막대가 움직인다. 진행 값마다 움직이지 않게 있음 여부만 본다.
            .dsBottomBar(animating: BottomState(isMaking: model.progress != nil, notice: model.notice)) { bottom }
            .navigationTitle(String(localized: .finishShareSheetTitle))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close, action: onClose)
                        .accessibilityLabel(String(localized: .commonClose))
                }
            }
        }
        .task { await model.loadCover() }
        .sheet(item: $model.sharing) { file in
            FinishShareActivity(url: file.url)
                .presentationDetents([.medium, .large])
                .ignoresSafeArea()
        }
    }

    /// 시안 6개 가로 고르기. 작은 썸네일(끝 무렵 한 장)과 이름.
    private var stylePicker: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            DSSectionHeader(String(localized: .finishShareSheetStyles))
                .padding(.horizontal, DSSpacing.s4)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.s3) {
                    ForEach(FinishShareStyle.allCases) { style in
                        styleThumb(style)
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
            }
        }
    }

    private func styleThumb(_ style: FinishShareStyle) -> some View {
        let selected = model.style == style
        return Button {
            model.select(style)
        } label: {
            VStack(spacing: DSSpacing.s2) {
                FinishShareCanvas(
                    card: model.card(for: style), cover: model.cover, time: FinishSharePolicy.posterTime(style)
                )
                .scaleEffect(Self.thumbWidth / FinishSharePolicy.canvas.width, anchor: .topLeading)
                .frame(width: Self.thumbWidth, height: Self.thumbWidth * 16 / 9, alignment: .topLeading)
                .clipShape(.rect(cornerRadius: DSRadius.md))
                .overlay {
                    RoundedRectangle(cornerRadius: DSRadius.md)
                        .strokeBorder(
                            selected ? DSColor.brand : DSColor.separator,
                            lineWidth: selected ? DSStroke.regular * 2 : DSStroke.hairline)
                }
                Text(verbatim: style.title)
                    .dsTextStyle(.meta)
                    .foregroundStyle(selected ? DSColor.ink : DSColor.inkSecondary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .disabled(model.isMaking)
        .accessibilityLabel(style.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    /// "소개할 문장" 고르기. 처음은 울림이 가장 높은 문장.
    private var quotePicker: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            DSSectionHeader(String(localized: .finishShareSheetQuote))
            ForEach(Array(model.data.sentences.enumerated()), id: \.offset) { index, sentence in
                let selected = model.quoteIndex == index
                Button {
                    model.selectQuote(index)
                } label: {
                    HStack(alignment: .top, spacing: DSSpacing.s3) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selected ? DSColor.brand : DSColor.inkTertiary)
                        Text(verbatim: sentence.text)
                            .dsTextStyle(.body)
                            .foregroundStyle(DSColor.ink)
                            .lineLimit(3)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(DSSpacing.s3)
                    .background(
                        selected ? DSColor.brandTint : DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
                }
                .buttonStyle(.plain)
                .disabled(model.isMaking)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.horizontal, DSSpacing.s4)
    }

    private var bottom: some View {
        DSErrorHost(model.notice, alignment: .center) { bottom(error: $0) }
    }

    private func bottom(error: DSInlineError?) -> some View {
        VStack(spacing: DSSpacing.s2) {
            if let progress = model.progress {
                ProgressView(value: progress)
                    .tint(DSColor.brand)
                Text(.finishShareSheetMaking)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            } else {
                error
            }
            Button {
                Task { await model.share() }
            } label: {
                DSBusyLabel(String(localized: .finishShareShare), isBusy: model.isMaking)
            }
            .dsPrimary(fullWidth: true)
            .disabled(model.isMaking)
        }
    }

    private static let thumbWidth: CGFloat = 72
    /// 미리보기 폭. 아래 시안 고르기와 문장 고르기가 한 화면에 보이게 작게 둔다.
    private static let previewWidth: CGFloat = 200
}

/// 미리보기 판. 영상과 같은 시간표로 되풀이한다. 판(360pt 폭)을 주어진 폭에 맞춰 줄인다.
struct FinishShareLoop: View {
    let card: FinishShareCard
    let cover: UIImage?
    @State private var start = Date()

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / FinishSharePolicy.canvas.width
            TimelineView(.periodic(from: start, by: 1 / Double(FinishSharePolicy.framesPerSecond))) { context in
                let length = FinishSharePolicy.duration(card.style)
                let elapsed = context.date.timeIntervalSince(start).truncatingRemainder(dividingBy: length)
                FinishShareCanvas(card: card, cover: cover, time: elapsed)
                    .scaleEffect(scale, anchor: .topLeading)
                    .frame(width: proxy.size.width, height: proxy.size.height, alignment: .topLeading)
            }
        }
        .aspectRatio(FinishSharePolicy.canvas, contentMode: .fit)
        // 시안을 바꾸면 처음부터 다시 재생한다.
        .onChange(of: card.style) { start = Date() }
    }
}

/// iOS 공유 시트.
struct FinishShareActivity: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

extension View {
    /// 결산 공유 시트를 띄운다. `model`이 있으면 뜨고, 닫으면 `onClose`.
    func finishShareSheet(model: FinishShareModel?, onClose: @escaping () -> Void) -> some View {
        sheet(
            isPresented: Binding(get: { model != nil }, set: { if !$0 { onClose() } })
        ) {
            if let model {
                FinishShareSheet(model: model, onClose: onClose)
            }
        }
    }
}

/// 아래 막대에 무엇이 보이는지.
private struct BottomState: Equatable {
    let isMaking: Bool
    let notice: String?
}
