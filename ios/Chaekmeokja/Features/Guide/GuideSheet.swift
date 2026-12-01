import DesignSystem
import SwiftUI

/// 사용자 가이드(서재 오른쪽 위 ?). 카드 네 장을 옆으로 넘긴다.
/// 모양은 "사용자 가이드 시안" 캔버스 A안(그림 1-B, 2-A, 3-B, 4-C).
struct GuideSheet: View {
    /// 이 기기에서 처음 저절로 뜬 것인지. 마지막 버튼이 "시작하기"가 된다.
    let isFirstTime: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var page = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                TabView(selection: $page) {
                    ForEach(GuidePage.all) { item in
                        GuidePageView(page: item)
                            .tag(item.id)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                pageDots
                    .padding(.top, DSSpacing.s3)
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                        .accessibilityLabel(String(localized: .guideClose))
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button(Self.buttonTitle(page: page, isFirstTime: isFirstTime)) {
                    DSMotion.perform(DSMotion.gentle) {
                        page = Self.next(page: page, close: { dismiss() })
                    }
                }
                .dsPrimary(fullWidth: true)
                .padding(DSSpacing.s4)
            }
        }
    }

    /// 아래 주 버튼 이름. `page`는 0부터, 마지막 장만 처음과 다시 보기가 다르다.
    static func buttonTitle(page: Int, isFirstTime: Bool) -> String {
        if page < GuidePage.all.count - 1 { return String(localized: .guideNext) }
        return isFirstTime ? String(localized: .guideStart) : String(localized: .guideClose)
    }

    /// 주 버튼을 눌렀을 때 갈 장. 마지막 장이면 `close()`를 부르고 그 장에 머문다.
    static func next(page: Int, close: () -> Void) -> Int {
        guard page < GuidePage.all.count - 1 else {
            close()
            return page
        }
        return page + 1
    }

    private var pageDots: some View {
        HStack(spacing: DSSpacing.s2) {
            ForEach(GuidePage.all) { item in
                Capsule()
                    .fill(item.id == page ? DSColor.ink : DSColor.separator)
                    .frame(width: item.id == page ? 20 : 8, height: 8)
            }
        }
        .dsAnimation(DSMotion.press, value: page)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: .guidePagePosition(page + 1)))
    }
}

/// 가이드 한 장.
struct GuidePage: Identifiable {
    let id: Int
    let title: String
    let body: String

    static let all: [GuidePage] = [
        GuidePage(id: 0, title: String(localized: .guideMarkTitle), body: String(localized: .guideMarkBody)),
        GuidePage(id: 1, title: String(localized: .guideCaptureTitle), body: String(localized: .guideCaptureBody)),
        GuidePage(id: 2, title: String(localized: .guidePickTitle), body: String(localized: .guidePickBody)),
        GuidePage(id: 3, title: String(localized: .guideBranchTitle), body: String(localized: .guideBranchBody)),
    ]
}

private struct GuidePageView: View {
    let page: GuidePage

    var body: some View {
        ScrollView {
            VStack(spacing: DSSpacing.s8) {
                illustration
                    .frame(maxWidth: .infinity)
                    .frame(height: 270)
                    .background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))
                    .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    .accessibilityHidden(true)
                VStack(spacing: DSSpacing.s3) {
                    Text(page.title)
                        .dsTextStyle(.screenTitle)
                        .foregroundStyle(DSColor.ink)
                    // 설명은 시스템 기본 크기(.body)라 역할을 붙이지 않는다.
                    Text(page.body)
                        .foregroundStyle(DSColor.inkSecondary)
                }
                .multilineTextAlignment(.center)
                .accessibilityElement(children: .combine)
            }
            .padding(.horizontal, DSSpacing.s6)
            .padding(.top, DSSpacing.s2)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder
    private var illustration: some View {
        switch page.id {
        case 0: LoopingIllustration(period: 3.6) { MarkIllustration(t: $0) }
        case 1: LoopingIllustration(period: 2.6) { CaptureIllustration(t: $0) }
        case 2: LoopingIllustration(period: 4.4) { PickIllustration(t: $0) }
        default: LoopingIllustration(period: 4.8) { BranchIllustration(t: $0) }
        }
    }
}

// MARK: 움직이는 그림

/// `period`초마다 0→1을 되풀이하는 진행 값으로 그림을 그린다. 동작 줄이기가 켜져 있으면 멈춘 한 장면만 그린다.
struct LoopingIllustration: View {
    let period: Double
    private let content: (Double) -> AnyView

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init<Content: View>(period: Double, @ViewBuilder content: @escaping (Double) -> Content) {
        self.period = period
        self.content = { AnyView(content($0)) }
    }

    /// 지난 시간에서 진행 값(0…1)을 낸다. 동작 줄이기면 완성 직전 한 장면(0.85)에 멈춘다.
    static func progress(elapsed: Double, period: Double, reduceMotion: Bool) -> Double {
        if reduceMotion { return 0.85 }
        return elapsed.truncatingRemainder(dividingBy: period) / period
    }

    var body: some View {
        if reduceMotion {
            content(Self.progress(elapsed: 0, period: period, reduceMotion: true))
        } else {
            TimelineView(.animation) { context in
                let seconds = context.date.timeIntervalSinceReferenceDate
                content(Self.progress(elapsed: seconds, period: period, reduceMotion: false))
            }
        }
    }
}

/// `t`가 `from`에서 `to`로 갈 때 0에서 1로 부드럽게 오르는 값. 앞은 0, 뒤는 1에 멈춘다.
private func ramp(_ t: Double, _ from: Double, _ to: Double) -> Double {
    let x = min(max((t - from) / (to - from), 0), 1)
    return x * x * (3 - 2 * x)
}

/// 한 바퀴 끝에서 사라지는 값(`from`부터 1에서 0으로).
private func fadeOut(_ t: Double, from: Double = 0.92) -> Double {
    1 - ramp(t, from, 1)
}

/// `start`부터 0 → 1.2 → 1로 튀는 크기.
private func pop(_ t: Double, _ start: Double) -> Double {
    let grow = ramp(t, start, start + 0.06)
    let settle = ramp(t, start + 0.06, start + 0.1)
    return max(grow * 1.2 - settle * 0.2, 0.001)
}

/// 그림 속 형광펜 색. 시스템 노랑을 옅게 쓴다.
private let highlighter = DSColor.highlighter

/// 220×180 좌표 안에 놓는 막대(책 쪽의 글줄).
private struct TextBar: View {
    let x: CGFloat
    let y: CGFloat
    let width: CGFloat
    let height: CGFloat
    var isMarked = false

    var body: some View {
        Capsule()
            .fill(isMarked ? DSColor.ink.opacity(0.8) : DSColor.surfaceSunken)
            .frame(width: width, height: height)
            .position(x: x + width / 2, y: y + height / 2)
    }
}

private struct WavyLine: Shape {
    let from: CGPoint
    let to: CGPoint

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: from)
        let third = (to.x - from.x) / 3
        path.addCurve(
            to: to,
            control1: CGPoint(x: from.x + third, y: from.y - 4),
            control2: CGPoint(x: from.x + third * 2, y: to.y + 4)
        )
        return path
    }
}

private struct Tip: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// 1쪽(1-B): 형광펜이 한 문장을 칠하며 지나가고, 이어서 펜이 다른 문장에 밑줄을 긋는다.
private struct MarkIllustration: View {
    let t: Double

    var body: some View {
        let sweep = ramp(t, 0.06, 0.32)
        let draw = ramp(t, 0.40, 0.66)
        let fade = fadeOut(t, from: 0.9)
        let markerX = 34 + 134 * ramp(t, 0.05, 0.32)
        let markerOpacity = ramp(t, 0, 0.05) * (1 - ramp(t, 0.32, 0.38))
        let penX = 38 + 144 * draw
        let penY = 117 - 2 * draw
        let penOpacity = ramp(t, 0.38, 0.41) * (1 - ramp(t, 0.66, 0.72))
        ZStack {
            RoundedRectangle(cornerRadius: DSRadius.md)
                .fill(DSColor.surface)
                .frame(width: 180, height: 168)
                .position(x: 110, y: 90)
            TextBar(x: 40, y: 28, width: 140, height: 8)
            RoundedRectangle(cornerRadius: DSRadius.sm)
                .fill(highlighter)
                .frame(width: 134 * sweep, height: 22)
                .position(x: 34 + 134 * sweep / 2, y: 55)
                .opacity(fade)
            TextBar(x: 40, y: 51, width: 122, height: 8, isMarked: true)
            TextBar(x: 40, y: 76, width: 130, height: 8)
            TextBar(x: 40, y: 100, width: 140, height: 8, isMarked: true)
            WavyLine(from: CGPoint(x: 38, y: 117), to: CGPoint(x: 182, y: 115))
                .trim(from: 0, to: draw)
                .stroke(DSColor.brand, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .opacity(fade)
            TextBar(x: 40, y: 136, width: 100, height: 8)
            marker
                .rotationEffect(.degrees(28), anchor: .bottom)
                .position(x: markerX, y: 56 - 24)
                .opacity(markerOpacity)
            pen
                .rotationEffect(.degrees(24), anchor: .bottom)
                .position(x: penX, y: penY - 23)
                .opacity(penOpacity)
        }
        .frame(width: 220, height: 180)
    }

    private var marker: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: DSRadius.sm).fill(DSColor.ink).frame(width: 16, height: 32)
            Rectangle().fill(DSColor.highlighterTip).frame(width: 16, height: 8)
            Tip().fill(DSColor.highlighterTip).frame(width: 14, height: 8)
        }
        .frame(height: 48)
    }

    private var pen: some View {
        VStack(spacing: 0) {
            RoundedRectangle(cornerRadius: DSRadius.sm).fill(DSColor.brand).frame(width: 10, height: 36)
            Tip().fill(DSColor.ink).frame(width: 10, height: 10)
        }
        .frame(height: 46)
    }
}

/// 2쪽(2-A): 표시한 쪽 둘레에 틀이 잡히고 찰칵 빛난다.
private struct CaptureIllustration: View {
    let t: Double

    var body: some View {
        let frameIn = ramp(t, 0, 0.25)
        let flash = 0.95 * ramp(t, 0.40, 0.46) * (1 - ramp(t, 0.46, 0.70))
        ZStack {
            RoundedRectangle(cornerRadius: DSRadius.md)
                .fill(DSColor.surface)
                .frame(width: 140, height: 140)
                .position(x: 110, y: 90)
            TextBar(x: 56, y: 40, width: 108, height: 7)
            RoundedRectangle(cornerRadius: DSRadius.sm)
                .fill(highlighter)
                .frame(width: 114, height: 18)
                .position(x: 52 + 57, y: 56 + 9)
            TextBar(x: 56, y: 62, width: 104, height: 7, isMarked: true)
            TextBar(x: 56, y: 86, width: 96, height: 7)
            TextBar(x: 56, y: 106, width: 108, height: 7, isMarked: true)
            WavyLine(from: CGPoint(x: 54, y: 120), to: CGPoint(x: 166, y: 118))
                .stroke(DSColor.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
            TextBar(x: 56, y: 136, width: 70, height: 7)
            Brackets()
                .stroke(DSColor.brand, style: StrokeStyle(lineWidth: 4, lineCap: .round, lineJoin: .round))
                .scaleEffect(1.18 - 0.18 * frameIn)
                .opacity(frameIn)
            RoundedRectangle(cornerRadius: DSRadius.md)
                .fill(DSColor.onCamera)
                .frame(width: 180, height: 164)
                .position(x: 110, y: 90)
                .opacity(flash)
        }
        .frame(width: 220, height: 180)
    }

    /// 사진 틀의 네 모서리.
    private struct Brackets: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            let corners: [(CGPoint, CGPoint, CGPoint)] = [
                (CGPoint(x: 26, y: 34), CGPoint(x: 26, y: 14), CGPoint(x: 46, y: 14)),
                (CGPoint(x: 174, y: 14), CGPoint(x: 194, y: 14), CGPoint(x: 194, y: 34)),
                (CGPoint(x: 194, y: 146), CGPoint(x: 194, y: 166), CGPoint(x: 174, y: 166)),
                (CGPoint(x: 46, y: 166), CGPoint(x: 26, y: 166), CGPoint(x: 26, y: 146)),
            ]
            for (start, corner, end) in corners {
                path.move(to: start)
                path.addLine(to: corner)
                path.addLine(to: end)
            }
            return path
        }
    }
}

/// 3쪽(3-B): 표시한 쪽 사진에서 문장 카드가 뽑혀 나와 체크되고, 추천 문장이 따라 나온다.
private struct PickIllustration: View {
    let t: Double

    var body: some View {
        let fade = fadeOut(t)
        let first = ramp(t, 0.10, 0.30)
        let second = ramp(t, 0.40, 0.58)
        let third = ramp(t, 0.70, 0.80)
        HStack(spacing: DSSpacing.s3) {
            thumbnail
            VStack(spacing: DSSpacing.s2) {
                PickCard(text: String(localized: .guideSampleQuestion), checkScale: pop(t, 0.32))
                    .scaleEffect(0.6 + 0.4 * first, anchor: .leading)
                    .offset(x: -80 * (1 - first))
                    .opacity(first * fade)
                PickCard(text: String(localized: .guideSampleAsk), checkScale: pop(t, 0.60))
                    .scaleEffect(0.6 + 0.4 * second, anchor: .leading)
                    .offset(x: -80 * (1 - second))
                    .opacity(second * fade)
                PickCard(text: String(localized: .guideSampleMap), checkScale: nil)
                    .offset(y: 8 * (1 - third))
                    .opacity(third * fade)
            }
        }
        .padding(.horizontal, DSSpacing.s3)
    }

    private var thumbnail: some View {
        ZStack {
            RoundedRectangle(cornerRadius: DSRadius.sm).fill(DSColor.surface).frame(width: 78, height: 110).position(
                x: 39, y: 55)
            TextBar(x: 10, y: 14, width: 58, height: 5)
            RoundedRectangle(cornerRadius: DSRadius.sm).fill(highlighter).frame(width: 60, height: 12).position(
                x: 37, y: 33)
            TextBar(x: 10, y: 31, width: 54, height: 5, isMarked: true)
            TextBar(x: 10, y: 48, width: 52, height: 5)
            TextBar(x: 10, y: 64, width: 58, height: 5, isMarked: true)
            WavyLine(from: CGPoint(x: 9, y: 74), to: CGPoint(x: 69, y: 73))
                .stroke(DSColor.brand, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            TextBar(x: 10, y: 88, width: 40, height: 5)
        }
        .frame(width: 78, height: 110)
        .scaleEffect(0.82)
        .frame(width: 64, height: 92)
    }
}

/// 3쪽 그림의 문장 카드. `checkScale`이 nil이면 고르지 않은 추천 문장.
private struct PickCard: View {
    let text: String
    let checkScale: Double?

    var body: some View {
        HStack(spacing: DSSpacing.s2) {
            if let checkScale {
                Circle()
                    .fill(DSColor.action)
                    .frame(width: 24, height: 24)
                    .overlay {
                        Image(systemName: "checkmark")
                            .dsTextStyle(.note)
                            .fontWeight(.bold)
                            .foregroundStyle(DSColor.onAction)
                            .scaleEffect(checkScale)
                    }
            } else {
                Circle()
                    .strokeBorder(DSColor.controlOff, lineWidth: 2)
                    .frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 0) {
                if checkScale == nil {
                    Text(.guideRecommended)
                        .dsTextStyle(.meta)
                        .fontWeight(.semibold)
                        .foregroundStyle(DSColor.brand)
                }
                Text(text)
                    .dsTextStyle(.body)
                    .fontWeight(checkScale == nil ? .regular : .semibold)
                    .foregroundStyle(checkScale == nil ? DSColor.inkSecondary : DSColor.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(DSSpacing.s3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
    }
}

/// 4쪽(4-C): 한 문장에서 선이 두 갈래로 내려가 해보기와 오늘의 문장이 된다.
private struct BranchIllustration: View {
    let t: Double

    var body: some View {
        let fade = fadeOut(t)
        let source = ramp(t, 0, 0.10)
        let draw = ramp(t, 0.14, 0.34)
        let left = ramp(t, 0.32, 0.42)
        let right = ramp(t, 0.44, 0.54)
        ZStack {
            Text(.guideSampleQuestion)
                .dsTextStyle(.body)
                .fontWeight(.semibold)
                .foregroundStyle(DSColor.ink)
                .frame(width: 220, height: 46)
                .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
                .position(x: 165, y: 23)
                .offset(y: -8 * (1 - source))
                .opacity(source * fade)
            ForEach([80.0, 250.0], id: \.self) { endX in
                Branch(endX: endX)
                    .trim(from: 0, to: draw)
                    .stroke(DSColor.brand, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .opacity(fade)
            }
            BranchCard(
                title: String(localized: .guideBranchAction), systemImage: "checklist",
                text: String(localized: .guideBranchActionText)
            )
            .position(x: 79, y: 160)
            .offset(y: 10 * (1 - left))
            .opacity(left * fade)
            BranchCard(
                title: String(localized: .guideBranchReminder), systemImage: "bell",
                text: String(localized: .guideBranchReminderText)
            )
            .position(x: 251, y: 160)
            .offset(y: 10 * (1 - right))
            .opacity(right * fade)
        }
        .frame(width: 330, height: 220)
    }

    /// 문장 카드 아래 가운데에서 `endX`의 카드 위로 내려가는 선 하나.
    private struct Branch: Shape {
        let endX: CGFloat

        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: 165, y: 46))
            path.addCurve(
                to: CGPoint(x: endX, y: 116),
                control1: CGPoint(x: 165, y: 80),
                control2: CGPoint(x: endX, y: 80)
            )
            return path
        }
    }
}

private struct BranchCard: View {
    let title: String
    let systemImage: String
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Label(title, systemImage: systemImage)
                .dsTextStyle(.note)
                .fontWeight(.semibold)
                .foregroundStyle(DSColor.brand)
            Text(text)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(DSSpacing.s3)
        .frame(width: 158, height: 84, alignment: .topLeading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))
    }
}
