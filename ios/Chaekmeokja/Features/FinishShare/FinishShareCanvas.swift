import DesignSystem
import SwiftUI
import UIKit

/// 결산 공유 판 한 장(360×640pt). `time`(초)에 따라 보이는 양이 정해진다. 같은 `time`이면 늘 같은 그림이라
/// 미리보기는 시계로, 영상은 프레임 시각으로 같은 판을 그린다. 움직임은 시안 원본(CSS keyframes)의 시각, 거리,
/// 곡선(cubic-bezier(.2,.8,.2,1)) 그대로 시각에서 바로 계산한다.
struct FinishShareCanvas: View {
    let card: FinishShareCard
    /// 책 표지 그림(`CoverImageStore`로 받은 것). 없으면 색 표지(`BookCover`).
    let cover: UIImage?
    let time: Double

    var body: some View {
        let boardLength = FinishSharePolicy.boardLength(card.style)
        let timeline = ShareTimeline(time: min(time, boardLength), length: boardLength)
        ZStack(alignment: .topLeading) {
            switch card.style {
            case .s1: CutsBoard(card: card, cover: cover, timeline: timeline)
            case .s2: HighlighterBoard(card: card, cover: cover, timeline: timeline)
            case .s3: IntoCoverBoard(card: card, cover: cover, timeline: timeline)
            case .s4: SplitPosterBoard(card: card, cover: cover, timeline: timeline)
            case .s5: CardFlipBoard(card: card, cover: cover, timeline: timeline)
            case .s6: GreenTypeBoard(card: card, cover: cover, timeline: timeline)
            }
            // 끝 장면. 본 장면이 끝난 뒤에만 그린다.
            if time > boardLength - ShareOutro.fadeIn {
                ShareOutro(card: card, time: time - boardLength)
            }
        }
        .frame(width: DSShareLayout.width, height: DSShareLayout.height, alignment: .topLeading)
        .background(DSShareColor.green)
        .clipped()
        // 판은 화면 모드와 글자 크기 설정과 상관없이 같은 그림이다.
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(card.allText.joined(separator: ", "))
    }
}

// MARK: - 움직임 계산

/// 한 요소의 모습(CSS `opacity`와 `transform`). 키 사이를 곡선으로 잇는다.
struct ShareFrame: Equatable {
    var opacity: Double = 1
    var x: CGFloat = 0
    var y: CGFloat = 0
    var scale: CGFloat = 1
    var scaleX: CGFloat = 1
    var rotation: Double = 0

    static let rest = ShareFrame()

    static func moved(x: CGFloat = 0, y: CGFloat = 0, rotation: Double = 0) -> ShareFrame {
        ShareFrame(x: x, y: y, rotation: rotation)
    }

    static func scaled(_ scale: CGFloat, y: CGFloat = 0) -> ShareFrame { ShareFrame(y: y, scale: scale) }

    static func stretched(_ scaleX: CGFloat) -> ShareFrame { ShareFrame(scaleX: scaleX) }

    var hidden: ShareFrame {
        var frame = self
        frame.opacity = 0
        return frame
    }

    func mixed(with other: ShareFrame, _ progress: Double) -> ShareFrame {
        let value = CGFloat(progress)
        return ShareFrame(
            opacity: opacity + (other.opacity - opacity) * progress,
            x: x + (other.x - x) * value,
            y: y + (other.y - y) * value,
            scale: scale + (other.scale - scale) * value,
            scaleX: scaleX + (other.scaleX - scaleX) * value,
            rotation: rotation + (other.rotation - rotation) * progress)
    }
}

/// 키 시각과 모습의 목록(CSS keyframes). 키 사이마다 곡선을 새로 건다(CSS `animation-timing-function`).
struct ShareTrack {
    let keys: [(time: Double, frame: ShareFrame)]

    func at(_ time: Double) -> ShareFrame {
        guard let first = keys.first, let last = keys.last else { return .rest }
        guard time > first.time else { return first.frame }
        for index in keys.indices.dropLast() {
            let from = keys[index]
            let to = keys[index + 1]
            let length = to.time - from.time
            guard time < to.time, length > 0 else { continue }
            return from.frame.mixed(with: to.frame, ShareEase.value((time - from.time) / length))
        }
        return last.frame
    }

    /// 시안 원본의 `Anim.show`. `start`에서 나타나 `end`로 와서 머물고, `out`이 있으면 그때 `exit`로 사라진다.
    /// 없으면 끝 0.25초 동안 사라진다(되풀이 이음매).
    static func show(
        _ start: Double, until out: Double?, from: ShareFrame, to end: ShareFrame, duration: Double,
        exit: ShareFrame, length: Double
    ) -> ShareTrack {
        var keys: [(time: Double, frame: ShareFrame)] = [(start, from.hidden), (start + duration, end)]
        if let out {
            keys += [(out, end), (out + 0.3, exit.hidden)]
        } else {
            keys += [(length - 0.25, end), (length, end.hidden)]
        }
        return ShareTrack(keys: keys)
    }
}

/// CSS `cubic-bezier(.2,.8,.2,1)`. 빨리 나와 천천히 멈춘다.
enum ShareEase {
    static func value(_ progress: Double) -> Double {
        let clamped = min(max(progress, 0), 1)
        func curve(_ t: Double, _ first: Double, _ second: Double) -> Double {
            3 * (1 - t) * (1 - t) * t * first + 3 * (1 - t) * t * t * second + t * t * t
        }
        var low = 0.0
        var high = 1.0
        var t = clamped
        for _ in 0..<32 {
            t = (low + high) / 2
            if curve(t, 0.2, 0.2) < clamped { low = t } else { high = t }
        }
        return curve(t, 0.8, 1)
    }
}

/// 판 하나의 시계. 시안 원본의 `Anim(T)`.
struct ShareTimeline {
    let time: Double
    let length: Double

    func show(
        _ start: Double, until out: Double? = nil, from: ShareFrame = .moved(y: 14), to end: ShareFrame = .rest,
        duration: Double = 0.35, exit: ShareFrame = .moved(y: -10)
    ) -> ShareFrame {
        ShareTrack.show(start, until: out, from: from, to: end, duration: duration, exit: exit, length: length)
            .at(time)
    }

    func path(_ keys: [(time: Double, frame: ShareFrame)]) -> ShareFrame {
        ShareTrack(keys: keys).at(time)
    }

    /// 낱말(글자)이 차례로 나오는 간격. 원본 간격을 넘지 않고, 긴 문장도 `span`초 안에 다 나온다.
    static func step(_ base: Double, count: Int, span: Double) -> Double {
        count > 1 ? min(base, span / Double(count - 1)) : base
    }
}

private struct ShareMotion: ViewModifier {
    let frame: ShareFrame
    var anchor: UnitPoint = .center

    func body(content: Content) -> some View {
        content
            .scaleEffect(x: frame.scale * frame.scaleX, y: frame.scale, anchor: anchor)
            .rotationEffect(.degrees(frame.rotation), anchor: anchor)
            .offset(x: frame.x, y: frame.y)
            .opacity(frame.opacity)
    }
}

extension View {
    /// 판 위 자리(CSS `position:absolute`의 left, top, right, bottom)에 놓고 움직임을 입힌다. left와 right가 다 있으면
    /// 그 사이로 늘어난다(CSS처럼 늘어난 상자가 움직임의 기준이다).
    fileprivate func pin(
        left: CGFloat? = nil, top: CGFloat? = nil, right: CGFloat? = nil, bottom: CGFloat? = nil,
        align: Alignment = .leading, motion: ShareFrame = .rest, anchor: UnitPoint = .center
    ) -> some View {
        let stretches = left != nil && right != nil
        return frame(maxWidth: stretches ? .infinity : nil, alignment: align)
            .modifier(ShareMotion(frame: motion, anchor: anchor))
            .padding(EdgeInsets(top: top ?? 0, leading: left ?? 0, bottom: bottom ?? 0, trailing: right ?? 0))
            .frame(
                width: DSShareLayout.width, height: DSShareLayout.height,
                alignment: bottom != nil ? .bottomLeading : .topLeading)
    }

    fileprivate func motion(_ frame: ShareFrame, anchor: UnitPoint = .center) -> some View {
        modifier(ShareMotion(frame: frame, anchor: anchor))
    }
}

// MARK: - 공통 조각

/// 책 표지. 그림이 있으면 그림, 없으면 색 표지. 시안 원본의 가짜 표지 자리다.
private struct ShareCover: View {
    let card: FinishShareCard
    let image: UIImage?
    let width: CGFloat
    let height: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: width, height: height)
                    .clipShape(.rect(cornerRadius: max(3, width / 40)))
            } else {
                BookCover(.xl, title: card.bookTitle, paletteIndex: card.paletteIndex)
                    .scaleEffect(width / BookCover.Size.xl.width)
                    .frame(width: width, height: height)
            }
        }
        .shadow(color: DSShareColor.coverShadow, radius: width / 10, y: width / 12)
    }
}

/// 표지 색으로 채운 면(S3 바탕, S4 위). 그림이 있으면 그림을 크게 흐리게, 없으면 색 표지의 색.
private struct ShareCoverFill: View {
    let card: FinishShareCard
    let image: UIImage?

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .blur(radius: DSShareLayout.coverBlur)
                DSShareColor.shade
            } else {
                BookCoverPalette.color(at: card.paletteIndex)
                LinearGradient(
                    colors: [Color.clear, DSShareColor.shade], startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
        .clipped()
    }
}

/// 울림 별 다섯. 울림만큼 찬다.
private struct ShareStars: View {
    let rating: Int
    var style: DSShareTextStyle = .star
    var color: Color = DSShareColor.star
    var off: Color = DSShareColor.starOff

    var body: some View {
        HStack(spacing: DSShareLayout.starGap) {
            ForEach(0..<5, id: \.self) { index in
                Text(verbatim: "\u{2605}")
                    .dsShareText(style)
                    .foregroundStyle(index < rating ? color : off)
            }
        }
    }
}

/// 숫자 칸 줄. 칸마다 `start + i×step`에 떠오른다.
private struct ShareStatRow: View {
    let stats: [FinishShareCard.Stat]
    let timeline: ShareTimeline
    let start: Double
    let step: Double
    var out: Double?
    var valueColor: Color = DSShareColor.onDark
    var labelColor: Color = DSShareColor.onDarkTertiary

    var body: some View {
        HStack(alignment: .top, spacing: DSShareLayout.statGap) {
            ForEach(Array(stats.enumerated()), id: \.offset) { index, stat in
                VStack(alignment: .leading, spacing: DSShareLayout.statLabelGap) {
                    Text(verbatim: stat.value)
                        .dsShareText(.statValue)
                        .foregroundStyle(valueColor)
                    Text(verbatim: stat.label)
                        .dsShareText(.statLabel)
                        .foregroundStyle(labelColor)
                }
                .lineLimit(1)
                .fixedSize()
                .motion(timeline.show(start + Double(index) * step, until: out))
            }
        }
    }
}

/// 끝 장면. 초록 바탕에 앱 아이콘이 떠오르고 앱 이름, App Store 검색 안내, 공식 배지가 시간차로 나온다.
/// `time`은 본 장면이 끝난 때부터 센 초(앞 `fadeIn`초는 음수). 영상의 마지막이라 사라지지 않는다.
struct ShareOutro: View {
    let card: FinishShareCard
    let time: Double

    /// 본 장면 끝과 겹쳐 바탕이 덮이는 시간.
    static let fadeIn = 0.25

    var body: some View {
        let clock = ShareTimeline(time: time, length: .infinity)
        ZStack {
            DSShareColor.green
                .opacity(min(max((time + Self.fadeIn) / Self.fadeIn, 0), 1))
            VStack(spacing: DSShareLayout.outroGap) {
                Image("AppLogo")
                    .resizable()
                    .frame(width: DSShareLayout.outroIcon, height: DSShareLayout.outroIcon)
                    .clipShape(.rect(cornerRadius: DSShareLayout.outroIconRadius))
                    .shadow(color: DSShareColor.coverShadow, radius: 12, y: 6)
                    .motion(clock.show(0.1, from: .scaled(0.6), to: .rest, duration: 0.45))
                Text(verbatim: card.brand)
                    .dsShareText(.outroName)
                    .foregroundStyle(DSShareColor.onDark)
                    .motion(clock.show(0.3))
                Text(verbatim: card.storeSearch)
                    .dsShareText(.outroSearch)
                    .foregroundStyle(DSShareColor.onDarkSecondary)
                    .motion(clock.show(0.4))
                Image("AppStoreBadge")
                    .resizable()
                    .scaledToFit()
                    .frame(height: DSShareLayout.outroBadgeHeight)
                    .accessibilityLabel(String(localized: .finishShareStoreBadge))
                    .motion(clock.show(0.5))
            }
        }
        .frame(width: DSShareLayout.width, height: DSShareLayout.height)
    }
}

/// 끝에 붙는 작은 앱 이름.
private struct ShareLogo: View {
    let card: FinishShareCard
    let timeline: ShareTimeline
    let start: Double
    var color: Color = DSShareColor.onDarkSecondary
    var bottom: CGFloat = 34

    var body: some View {
        Text(verbatim: card.brand)
            .dsShareText(.logo)
            .foregroundStyle(color)
            .pin(left: DSShareLayout.margin, bottom: bottom, motion: timeline.show(start))
    }
}

/// 낱말을 줄에 채워 놓는 판(CSS `word-break: keep-all`). 줄 높이는 글자 역할의 줄 상자 높이다.
private struct ShareFlow: Layout {
    let gap: CGFloat
    let lineHeight: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        let placed = ShareFit.arrange(widths, gap: gap, width: proposal.width ?? .infinity)
        let used = placed.map { $0.x + widths[$0.index] }.max() ?? 0
        return CGSize(width: proposal.width ?? used, height: CGFloat(ShareFit.rowCount(placed)) * lineHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let widths = subviews.map { $0.sizeThatFits(.unspecified).width }
        for spot in ShareFit.arrange(widths, gap: gap, width: bounds.width) {
            subviews[spot.index].place(
                at: CGPoint(x: bounds.minX + spot.x, y: bounds.minY + CGFloat(spot.row) * lineHeight),
                anchor: .topLeading, proposal: .unspecified)
        }
    }
}

/// 긴 문장을 판에 맞추는 계산.
enum ShareFit {
    struct Spot {
        let index: Int
        let x: CGFloat
        let row: Int
    }

    /// 낱말 폭을 줄에 채운다. 줄에 안 들어가면 다음 줄.
    static func arrange(_ widths: [CGFloat], gap: CGFloat, width: CGFloat) -> [Spot] {
        var spots: [Spot] = []
        var x: CGFloat = 0
        var row = 0
        for (index, wordWidth) in widths.enumerated() {
            if x > 0, x + wordWidth > width + 0.5 {
                row += 1
                x = 0
            }
            spots.append(Spot(index: index, x: x, row: row))
            x += wordWidth + gap
        }
        return spots
    }

    static func rowCount(_ spots: [Spot]) -> Int { (spots.last?.row ?? -1) + 1 }

    static func words(_ text: String) -> [String] {
        text.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
    }

    /// `text`가 `width` 폭에서 `maxHeight` 안에 들어가는 가장 큰 배율(1에서 0.05씩, `minQuoteScale`까지).
    static func scale(_ text: String, style: DSShareTextStyle, width: CGFloat, maxHeight: CGFloat) -> CGFloat {
        var scale: CGFloat = 1
        while scale > FinishSharePolicy.minQuoteScale {
            if height(text, style: style.scaled(scale), width: width) <= maxHeight { return scale }
            scale -= 0.05
        }
        return FinishSharePolicy.minQuoteScale
    }

    static func height(_ text: String, style: DSShareTextStyle, width: CGFloat) -> CGFloat {
        let attributes: [NSAttributedString.Key: Any] = [.font: style.uiFont, .kern: style.tracking]
        let widths = words(text).map { ($0 as NSString).size(withAttributes: attributes).width }
        let rows = rowCount(arrange(widths, gap: style.size * DSShareLayout.wordGap, width: width))
        return CGFloat(rows) * style.linePoints
    }
}

/// 문장 본문. 낱말마다(또는 글자마다) 따로 나타나고, 형광펜이 낱말 뒤로 그어질 수 있다.
private struct ShareWords: View {
    let text: String
    let style: DSShareTextStyle
    let color: Color
    /// 낱말 `i`의 모습.
    var word: (Int) -> ShareFrame = { _ in .rest }
    /// 글자 `i`(빈칸 포함 전체 순서)의 모습. 있으면 낱말을 글자로 나눠 그린다.
    var character: ((Int) -> ShareFrame)?
    /// 낱말 `i` 뒤 형광펜이 그어진 정도(0~1).
    var highlight: ((Int) -> CGFloat)?

    var body: some View {
        let words = ShareFit.words(text)
        let starts = Self.characterStarts(words)
        let gap = style.size * DSShareLayout.wordGap
        ShareFlow(gap: gap, lineHeight: style.linePoints) {
            ForEach(Array(words.enumerated()), id: \.offset) { index, word in
                wordView(word, firstCharacter: starts[index])
                    .fixedSize()
                    .background(alignment: .topLeading) {
                        if let highlight {
                            GeometryReader { proxy in
                                DSShareColor.highlighter
                                    .frame(
                                        width: (proxy.size.width + gap) * highlight(index),
                                        height: style.linePoints * DSShareLayout.highlightHeight
                                    )
                                    .offset(y: style.linePoints * DSShareLayout.highlightTop)
                            }
                        }
                    }
                    .motion(self.word(index))
            }
        }
    }

    @ViewBuilder
    private func wordView(_ word: String, firstCharacter: Int) -> some View {
        if let character {
            HStack(spacing: 0) {
                ForEach(Array(word.enumerated()), id: \.offset) { offset, letter in
                    Text(verbatim: String(letter))
                        .dsShareText(style)
                        .foregroundStyle(color)
                        .motion(character(firstCharacter + offset))
                }
            }
        } else {
            Text(verbatim: word)
                .dsShareText(style)
                .foregroundStyle(color)
        }
    }

    /// 낱말마다 첫 글자의 전체 순서(낱말 사이 빈칸도 한 글자로 센다).
    static func characterStarts(_ words: [String]) -> [Int] {
        var starts: [Int] = []
        var next = 0
        for word in words {
            starts.append(next)
            next += word.count + 1
        }
        return starts
    }

    /// 전체 글자 수(빈칸 포함).
    static func characterCount(_ text: String) -> Int {
        let words = ShareFit.words(text)
        return words.reduce(0) { $0 + $1.count } + max(words.count - 1, 0)
    }
}

/// 문장 자리의 글자 역할. 길면 판의 `maxHeight` 안에 들도록 줄인다.
private func fittedQuote(
    _ card: FinishShareCard, size: CGFloat, lineHeight: CGFloat, width: CGFloat, maxHeight: CGFloat
) -> DSShareTextStyle {
    let style = DSShareTextStyle.quote(size: size, lineHeight: lineHeight)
    return style.scaled(ShareFit.scale(card.focusText, style: style, width: width, maxHeight: maxHeight))
}

/// 판 안쪽 폭(좌우 28).
private let innerWidth = DSShareLayout.width - DSShareLayout.margin * 2

// MARK: - S1 컷 셋

/// 표지 → 문장 → 오늘 기록. 장면 사이를 짙은 초록 띠가 아래에서 위로 쓸고 지나간다.
private struct CutsBoard: View {
    /// 원본 자리에서 잰 사이: 제목(418) 아래 저자(452), 두 줄 문장(220) 아래 별(330).
    private static let authorGap: CGFloat = 452 - 418 - DSShareTextStyle.titleLarge.linePoints
    private static let starsGap: CGFloat = 330 - 220 - 2 * 27 * 1.45

    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    var body: some View {
        let quote = fittedQuote(card, size: 27, lineHeight: 1.45, width: innerWidth, maxHeight: 200)
        let words = ShareFit.words(card.focusText).count
        let step = ShareTimeline.step(0.09, count: words, span: 0.6)
        // 1. 표지
        ShareCover(card: card, image: cover, width: 170, height: 248)
            .pin(
                left: 0, top: 120, right: 0, align: .center,
                motion: timeline.show(0.1, until: 2.3, from: .scaled(1.12), duration: 0.5))
        Text(verbatim: card.caption)
            .dsShareText(DSShareTextStyle(.sansMedium, size: 12, tracking: 0.96))
            .foregroundStyle(DSShareColor.greenLight)
            .pin(left: 0, top: 396, right: 0, align: .center, motion: timeline.show(0.35, until: 2.3))
        VStack(spacing: 0) {
            Text(verbatim: card.bookTitle)
                .dsShareText(.titleLarge)
                .foregroundStyle(DSShareColor.onDark)
                .lineLimit(2)
                .motion(timeline.show(0.45, until: 2.3))
            if let author = card.author {
                Text(verbatim: author)
                    .dsShareText(.author)
                    .foregroundStyle(DSShareColor.onDarkSecondary)
                    .lineLimit(1)
                    .padding(.top, Self.authorGap)
                    .motion(timeline.show(0.55, until: 2.3))
            }
        }
        .multilineTextAlignment(.center)
        .pin(left: DSShareLayout.margin, top: 418, right: DSShareLayout.margin, align: .top)
        // 2. 문장
        if card.hasQuote {
            Text(verbatim: "\u{201C}")
                .dsShareText(.mark)
                .foregroundStyle(DSShareColor.greenLight)
                .pin(left: DSShareLayout.margin, top: 170, motion: timeline.show(2.75, until: 5.1))
        }
        VStack(alignment: .leading, spacing: 0) {
            ShareWords(
                text: card.focusText, style: quote, color: DSShareColor.onDark,
                word: { timeline.show(2.85 + Double($0) * step, until: 5.1, from: .moved(y: 12)) })
            if let rating = card.rating {
                ShareStars(rating: rating)
                    .padding(.top, Self.starsGap)
                    .motion(timeline.show(3.45, until: 5.1))
            }
        }
        .pin(left: DSShareLayout.margin, top: 220, right: DSShareLayout.margin)
        HStack(spacing: DSShareLayout.coverRowGapTight) {
            ShareCover(card: card, image: cover, width: 30, height: 44)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: card.bookTitle)
                    .dsShareText(.titleTiny)
                    .foregroundStyle(DSShareColor.onDark)
                if let author = card.author {
                    Text(verbatim: author)
                        .dsShareText(.bylineSmall)
                        .foregroundStyle(DSShareColor.onDarkTertiary)
                }
            }
            .lineLimit(1)
        }
        .pin(
            left: DSShareLayout.margin, right: DSShareLayout.margin, bottom: 96, motion: timeline.show(3.6, until: 5.1))
        // 3. 오늘 기록
        Text(verbatim: card.caption)
            .dsShareText(DSShareTextStyle(.sansMedium, size: 12))
            .foregroundStyle(DSShareColor.greenLight)
            .pin(left: DSShareLayout.margin, top: 190, motion: timeline.show(5.45))
        Text(verbatim: card.headline)
            .dsShareText(.headline)
            .foregroundStyle(DSShareColor.onDark)
            .fixedSize()
            .pin(left: DSShareLayout.margin, top: 214, motion: timeline.show(5.55))
        ShareStatRow(stats: card.stats, timeline: timeline, start: 5.7, step: 0.1)
            .pin(left: DSShareLayout.margin, top: 330)
        ShareLogo(card: card, timeline: timeline, start: 5.95)
        // 장면 사이 띠
        wipe(2.2)
        wipe(4.95)
    }

    private func wipe(_ start: Double) -> some View {
        DSShareColor.greenDeep
            .frame(width: DSShareLayout.width, height: DSShareLayout.height)
            .motion(
                timeline.path([
                    (0, .moved(y: DSShareLayout.height)), (start, .moved(y: DSShareLayout.height)),
                    (start + 0.28, .rest), (start + 0.56, .moved(y: -DSShareLayout.height)),
                ]))
    }
}

// MARK: - S2 형광펜

/// 종이 위 문장에 형광펜이 그어지고, 아래 초록 띠가 올라온다. 장면 하나.
private struct HighlighterBoard: View {
    /// 두 줄 문장(210) 아래 별(318).
    private static let starsGap: CGFloat = 318 - 210 - 2 * 28 * 1.5

    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    var body: some View {
        let quote = fittedQuote(card, size: 28, lineHeight: 1.5, width: innerWidth, maxHeight: 182)
        DSShareColor.paper
            .frame(width: DSShareLayout.width, height: DSShareLayout.height)
        HStack(spacing: DSShareLayout.coverRowGap) {
            ShareCover(card: card, image: cover, width: 46, height: 68)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: card.caption)
                    .dsShareText(.tagSmall)
                    .foregroundStyle(DSShareColor.green)
                Text(verbatim: card.bookTitle)
                    .dsShareText(.title)
                    .foregroundStyle(DSShareColor.ink)
                    .padding(.top, DSShareLayout.bylineGap)
                if let author = card.author {
                    Text(verbatim: author)
                        .dsShareText(.byline)
                        .foregroundStyle(DSShareColor.inkMuted)
                }
            }
            .lineLimit(1)
        }
        .pin(left: DSShareLayout.margin, top: 56, right: DSShareLayout.margin, motion: timeline.show(0.1))
        VStack(alignment: .leading, spacing: 0) {
            ShareWords(
                text: card.focusText, style: quote, color: DSShareColor.ink,
                highlight: highlight(words: ShareFit.words(card.focusText))
            )
            .motion(timeline.show(0.35))
            if let rating = card.rating {
                ShareStars(rating: rating, color: DSShareColor.green, off: DSShareColor.starOffOnPaper)
                    .padding(.top, Self.starsGap)
                    .motion(timeline.show(1.8))
            }
        }
        .pin(left: DSShareLayout.margin, top: 210, right: DSShareLayout.margin)
        DSShareColor.green
            .frame(width: DSShareLayout.width, height: 190)
            .pin(left: 0, bottom: 0, motion: timeline.show(2.2, from: .moved(y: 190), duration: 0.45))
        ShareStatRow(stats: card.stats, timeline: timeline, start: 2.55, step: 0.1)
            .pin(left: DSShareLayout.margin, bottom: 96)
        ShareLogo(card: card, timeline: timeline, start: 2.9)
    }

    /// 형광펜은 1.0초부터 0.8초 동안 글자 수 비율대로 낱말마다 왼쪽에서 오른쪽으로 그어지고, 끝 0.25초에 걷힌다.
    private func highlight(words: [String]) -> (Int) -> CGFloat {
        let total = Double(max(1, words.reduce(0) { $0 + $1.count }))
        var before: [Double] = []
        var sum = 0.0
        for word in words {
            before.append(sum)
            sum += Double(word.count)
        }
        let sweep = 0.8
        let fade = timeline.path([(6.25, .stretched(1)), (6.5, .stretched(0))]).scaleX
        return { index in
            let start = 1.0 + sweep * before[index] / total
            let length = sweep * Double(words[index].count) / total
            let drawn = min(max((timeline.time - start) / length, 0), 1)
            return CGFloat(drawn) * fade
        }
    }
}

// MARK: - S3 표지 속으로

/// 표지가 커지며 화면을 채우고, 그 색 위에 문장. 끝에 표지가 작게 돌아온다.
private struct IntoCoverBoard: View {
    /// 두 줄 문장(212) 아래 별(318).
    private static let starsGap: CGFloat = 318 - 212 - 2 * 27 * 1.45

    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    var body: some View {
        let quote = fittedQuote(card, size: 27, lineHeight: 1.45, width: innerWidth, maxHeight: 126)
        let words = ShareFit.words(card.focusText).count
        let step = ShareTimeline.step(0.09, count: words, span: 0.6)
        ShareCoverFill(card: card, image: cover)
            .frame(width: DSShareLayout.width, height: DSShareLayout.height)
            .opacity(
                timeline.path([
                    (0, .rest.hidden), (1.85, .rest.hidden), (2.15, .rest), (7.2, .rest), (7.5, .rest.hidden),
                ]).opacity)
        ShareCover(card: card, image: cover, width: 168, height: 246)
            .pin(
                left: 96, top: 180,
                motion: timeline.path([
                    (0, ShareFrame.scaled(0.9).hidden), (0.1, ShareFrame.scaled(0.9).hidden), (0.5, .rest),
                    (1.5, .rest), (2.1, .scaled(5.5)), (2.4, ShareFrame.scaled(5.5).hidden),
                ]),
                anchor: UnitPoint(x: 0.62, y: 0.3))
        Text(verbatim: card.caption)
            .dsShareText(DSShareTextStyle(.sansMedium, size: 12))
            .foregroundStyle(DSShareColor.onDarkSecondary)
            .pin(left: DSShareLayout.margin, top: 128, motion: timeline.show(0.4, until: 1.6))
        VStack(alignment: .leading, spacing: 0) {
            ShareWords(
                text: card.focusText, style: quote, color: DSShareColor.onDark,
                word: { timeline.show(2.45 + Double($0) * step, from: .moved(y: 12)) })
            if let rating = card.rating {
                ShareStars(rating: rating)
                    .padding(.top, Self.starsGap)
                    .motion(timeline.show(3.1))
            }
        }
        .pin(left: DSShareLayout.margin, top: 212, right: DSShareLayout.margin)
        DSShareColor.onDarkRule
            .frame(height: DSShareLayout.rule)
            .pin(
                left: DSShareLayout.margin, top: 400, right: DSShareLayout.margin,
                motion: timeline.show(3.6, from: .stretched(0), to: .stretched(1)), anchor: .leading)
        HStack(spacing: DSShareLayout.coverRowGap) {
            ShareCover(card: card, image: cover, width: 36, height: 52)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: card.bookTitle)
                    .dsShareText(.titleSmall)
                    .foregroundStyle(DSShareColor.onDark)
                Text(verbatim: [card.author, card.caption].compactMap { $0 }.joined(separator: ", "))
                    .dsShareText(.bylineSmall)
                    .foregroundStyle(DSShareColor.onDarkTertiary)
            }
            .lineLimit(1)
        }
        .pin(left: DSShareLayout.margin, top: 424, right: DSShareLayout.margin, motion: timeline.show(3.75))
        ShareStatRow(stats: card.stats, timeline: timeline, start: 3.95, step: 0.1)
            .pin(left: DSShareLayout.margin, top: 506)
        ShareLogo(card: card, timeline: timeline, start: 4.3)
    }
}

// MARK: - S4 분할 포스터

/// 위는 표지, 아래는 초록. 전환 없이 시간차로만 올라온다.
private struct SplitPosterBoard: View {
    /// 두 줄 문장(346) 아래 별(426), 별 아래 책 줄(452). 문장 대신 제목이면 제목 아래 저자.
    private static let starsGap: CGFloat = 426 - 346 - 2 * 24 * 1.45
    private static let bylineGap: CGFloat = 452 - 426 - DSShareTextStyle.star.linePoints
    private static let bylineGapAlone: CGFloat = 10

    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    var body: some View {
        let quote = fittedQuote(card, size: 24, lineHeight: 1.45, width: innerWidth, maxHeight: 84)
        ShareCoverFill(card: card, image: cover)
            .frame(width: DSShareLayout.width, height: 300)
            .pin(left: 0, top: 0)
        ShareCover(card: card, image: cover, width: 150, height: 220)
            .pin(
                left: 0, top: 40, right: 0, align: .center,
                motion: timeline.show(0.1, from: .scaled(0.96, y: 24), duration: 0.5))
        Text(verbatim: card.caption)
            .dsShareText(.tag)
            .foregroundStyle(DSShareColor.greenLight)
            .pin(left: DSShareLayout.margin, top: 322, motion: timeline.show(0.4))
        VStack(alignment: .leading, spacing: 0) {
            ShareWords(text: card.focusText, style: quote, color: DSShareColor.onDark)
                .motion(timeline.show(0.5))
            if let rating = card.rating {
                ShareStars(rating: rating)
                    .padding(.top, Self.starsGap)
                    .motion(timeline.show(0.62))
            }
            if let line = byline {
                Text(verbatim: line)
                    .dsShareText(DSShareTextStyle(.sansRegular, size: 12))
                    .foregroundStyle(DSShareColor.onDarkTertiary)
                    .lineLimit(1)
                    .padding(.top, card.hasQuote ? Self.bylineGap : Self.bylineGapAlone)
                    .motion(timeline.show(0.7))
            }
        }
        .pin(left: DSShareLayout.margin, top: 346, right: DSShareLayout.margin)
        ShareStatRow(stats: card.stats, timeline: timeline, start: 0.85, step: 0.08)
            .pin(left: DSShareLayout.margin, top: 498)
        ShareLogo(card: card, timeline: timeline, start: 1.1)
    }

    /// 문장 아래 "책 제목, 저자". 문장 대신 책 제목을 쓰면 저자만.
    private var byline: String? {
        card.hasQuote ? [card.bookTitle, card.author].compactMap { $0 }.joined(separator: ", ") : card.author
    }
}

// MARK: - S5 카드 넘김

/// 표지, 문장, 기록 카드가 쌓여 있고 한 장씩 왼쪽으로 넘어간다.
private struct CardFlipBoard: View {
    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    private static let inner = DSShareLayout.cardWidth - DSShareLayout.cardPaddingHorizontal * 2

    var body: some View {
        stackCard(depth: 2, away: nil, rotation: 4, background: DSShareColor.greenDeep) { recordCard }
        stackCard(depth: 1, away: 4.6, rotation: -3, background: DSShareColor.onDark) { quoteCard }
        stackCard(depth: 0, away: 2.2, rotation: 1, background: DSShareColor.paper) { coverCard }
        ShareLogo(card: card, timeline: timeline, start: 0.6, bottom: 60)
    }

    private func stackCard(
        depth: Int, away: Double?, rotation: Double, background: Color, @ViewBuilder content: () -> some View
    ) -> some View {
        let lag = 0.08 * Double(depth)
        let motion: ShareFrame =
            if let away {
                timeline.path([
                    (0, ShareFrame.moved(y: 30, rotation: rotation).hidden),
                    (0.1 + lag, ShareFrame.moved(y: 30, rotation: rotation).hidden),
                    (0.5 + lag, .moved(rotation: rotation)), (away, .moved(rotation: rotation)),
                    (away + 0.4, .moved(x: -1.3 * DSShareLayout.cardWidth, rotation: -14)),
                ])
            } else {
                timeline.show(0.1, from: .moved(y: 30))
            }
        return content()
            .frame(width: DSShareLayout.cardWidth, height: DSShareLayout.cardHeight)
            .background(background)
            .clipShape(.rect(cornerRadius: DSShareLayout.cardRadius))
            .shadow(
                color: DSShareColor.cardShadow, radius: DSShareLayout.cardShadowRadius, y: DSShareLayout.cardShadowY
            )
            .pin(left: 40, top: 120, motion: motion)
    }

    private var coverCard: some View {
        VStack(spacing: DSShareLayout.cardGap) {
            ShareCover(card: card, image: cover, width: 130, height: 190)
            Text(verbatim: card.caption)
                .dsShareText(DSShareTextStyle(.sansMedium, size: 11))
                .foregroundStyle(DSShareColor.green)
            Text(verbatim: card.bookTitle)
                .dsShareText(.titleCard)
                .foregroundStyle(DSShareColor.ink)
                .lineLimit(1)
                .padding(.horizontal, DSShareLayout.cardPaddingHorizontal)
        }
    }

    private var quoteCard: some View {
        let quote = fittedQuote(card, size: 23, lineHeight: 1.5, width: Self.inner, maxHeight: 186)
        return VStack(alignment: .leading, spacing: 0) {
            if card.hasQuote {
                Text(verbatim: "\u{201C}")
                    .dsShareText(.markSmall)
                    .foregroundStyle(DSShareColor.greenLight)
                    .padding(.bottom, DSShareLayout.cardMarkGap)
            }
            ShareWords(text: card.focusText, style: quote, color: DSShareColor.ink)
            if let rating = card.rating {
                ShareStars(rating: rating, color: DSShareColor.green, off: DSShareColor.starOffOnPaper)
                    .padding(.top, DSShareLayout.cardStarsGap)
            }
            Text(verbatim: [card.bookTitle, card.author].compactMap { $0 }.joined(separator: ", "))
                .dsShareText(DSShareTextStyle(.sansRegular, size: 12))
                .foregroundStyle(DSShareColor.inkMuted)
                .lineLimit(1)
                .padding(.top, DSShareLayout.cardTitleGap)
        }
        .padding(.horizontal, DSShareLayout.cardPaddingHorizontal)
        .padding(.vertical, DSShareLayout.cardPaddingVertical)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var recordCard: some View {
        VStack(alignment: .leading, spacing: DSShareLayout.cardStatGap) {
            Text(verbatim: card.caption)
                .dsShareText(DSShareTextStyle(.sansMedium, size: 12))
                .foregroundStyle(DSShareColor.greenLight)
            ForEach(Array(card.stats.enumerated()), id: \.offset) { _, stat in
                VStack(alignment: .leading, spacing: DSShareLayout.statLabelGap) {
                    Text(verbatim: stat.value)
                        .dsShareText(.statValueLarge)
                        .foregroundStyle(DSShareColor.onDark)
                    Text(verbatim: stat.label)
                        .dsShareText(.statLabelLarge)
                        .foregroundStyle(DSShareColor.onDarkQuiet)
                }
                .lineLimit(1)
            }
        }
        .padding(.horizontal, DSShareLayout.cardPaddingHorizontal)
        .padding(.vertical, DSShareLayout.cardPaddingVertical)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

// MARK: - S6 초록 다듬기

/// 위에 표지와 책, 문장을 빠르게 한 글자씩 쓰고, 별, 줄, 숫자가 시간차로 나온다.
private struct GreenTypeBoard: View {
    /// 두 줄 문장(270) 아래 별(372). 머리 글 묶음 아래 여백.
    private static let starsGap: CGFloat = 372 - 270 - 2 * 29 * 1.5
    private static let headerBottom: CGFloat = 4

    let card: FinishShareCard
    let cover: UIImage?
    let timeline: ShareTimeline

    var body: some View {
        let quote = fittedQuote(card, size: 29, lineHeight: 1.5, width: innerWidth, maxHeight: 121)
        let count = ShareWords.characterCount(card.focusText)
        let step = ShareTimeline.step(0.045, count: count + 1, span: 2.6)
        let typed = 0.7 + Double(count) * step
        HStack(alignment: .bottom, spacing: DSShareLayout.coverRowGapWide) {
            ShareCover(card: card, image: cover, width: 72, height: 106)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: card.caption)
                    .dsShareText(.tagSmall)
                    .foregroundStyle(DSShareColor.greenLight)
                Text(verbatim: card.bookTitle)
                    .dsShareText(.title)
                    .foregroundStyle(DSShareColor.onDark)
                    .lineLimit(2)
                    .padding(.top, DSShareLayout.bylineGapWide)
                if let author = card.author {
                    Text(verbatim: author)
                        .dsShareText(.byline)
                        .foregroundStyle(DSShareColor.onDarkTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.bottom, Self.headerBottom)
        }
        .pin(
            left: DSShareLayout.margin, top: 64, right: DSShareLayout.margin,
            motion: timeline.show(0.1, from: .moved(y: 18)))
        if card.hasQuote {
            Text(verbatim: "\u{201C}")
                .dsShareText(.mark)
                .foregroundStyle(DSShareColor.greenLight)
                .pin(left: DSShareLayout.margin, top: 226, motion: timeline.show(0.55))
        }
        VStack(alignment: .leading, spacing: 0) {
            ShareWords(
                text: card.focusText, style: quote, color: DSShareColor.onDark,
                character: { timeline.show(0.7 + Double($0) * step, from: .moved(y: 6), duration: 0.12) })
            if let rating = card.rating {
                ShareStars(rating: rating, style: .starLarge)
                    .padding(.top, Self.starsGap)
                    .motion(timeline.show(typed + 0.1, from: .scaled(0.6), to: .rest))
            }
        }
        .pin(left: DSShareLayout.margin, top: 270, right: DSShareLayout.margin)
        DSShareColor.onDarkRule
            .frame(height: DSShareLayout.rule)
            .pin(
                left: DSShareLayout.margin, top: 440, right: DSShareLayout.margin,
                motion: timeline.show(typed + 0.3, from: .stretched(0), to: .stretched(1)), anchor: .leading)
        ShareStatRow(stats: card.stats, timeline: timeline, start: typed + 0.4, step: 0.09)
            .pin(left: DSShareLayout.margin, top: 466)
        ShareLogo(card: card, timeline: timeline, start: typed + 0.7)
    }
}
