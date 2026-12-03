import DesignSystem
import SwiftUI

/// 인생문장 순간(SEO-277, SEO-284). 울림 장에서 기둥을 마지막 단계(인생문장)에 놓으면 울림 장 위에 덮인다.
/// 바탕이 어두워지고, 흰 문장 카드가 금색 테두리의 검은 카드로 뒤집히며 조각이 터지고 묵직한 떨림이 잦아든 뒤
/// "인생문장" 제목이 튀어 오른다. 모양과 순서는 시제품(`FlowPrototypeView`의 `LifeMomentStage`)을 따른다.
/// "감정 고르기"를 누르면 닫혀 같은 장의 칩 화면으로 돌아간다.
///
/// 동작 줄이기면 뒤집기·조각·빛 줄 없이 검은 카드와 제목이 흐려지며 나타난다(`Style.fade`).
struct LifeMomentView: View {
    /// 움직임 모양.
    enum Style: Equatable {
        /// 카드가 뒤집히고 조각이 터진다.
        case flip
        /// 뒤집기·조각 없이 흐려지며 나타난다.
        case fade
    }

    /// 카드 테두리. 인생문장 금색 선.
    static let border: Color = DSColor.lifeGoldLine
    /// 제목 "인생문장" 색.
    static let titleColor: Color = DSColor.lifeGold
    /// 제목.
    static var title: String { String(localized: .feelingLifeMomentTitle) }
    /// 닫는 버튼.
    static var chooseEmotionTitle: String { String(localized: .feelingLifeMomentChooseEmotion) }

    static func resolved(reduceMotion: Bool) -> Style {
        reduceMotion ? .fade : .flip
    }

    /// 조각이 터질 때의 떨림. 1은 묵직하게 한 번, 2부터는 잦아드는 딱딱한 떨림(`burstTicks`번).
    static func burstFeedback(tick: Int) -> SensoryFeedback? {
        guard tick > 0 else { return nil }
        if tick == 1 { return .impact(weight: .heavy, intensity: 1) }
        let fading = max(burstFadeFloor, burstFadeStart - Double(tick - 2) * burstFadeStep)
        return .impact(flexibility: .rigid, intensity: fading)
    }

    /// 놓은 뒤 순간이 시작하기까지, 어두워진 뒤 뒤집기까지, 뒤집기 뒤 조각이 터지기까지(초).
    private static let startDelay: Duration = .seconds(0.2)
    private static let flipDelay: Duration = .seconds(0.35)
    private static let burstDelay: Duration = .seconds(0.38)
    /// 잦아드는 떨림의 횟수와 간격, 첫 세기, 한 번마다 줄어드는 세기, 가장 약한 세기.
    private static let burstTicks = 7
    private static let burstInterval: Duration = .milliseconds(55)
    private static let burstFadeStart: Double = 0.9
    private static let burstFadeStep: Double = 0.11
    private static let burstFadeFloor: Double = 0.2
    /// 바탕의 짙기. 덮이자마자 반쯤 어둡고, 순간이 시작하면 거의 검정이 된다.
    private static let veilOpacity: Double = 0.6
    private static let dimOpacity: Double = 0.96
    /// 제목 위 여백.
    private static let titleTop: CGFloat = 70
    /// 카드 뒷면 테두리 두께.
    static let borderWidth: CGFloat = 2
    /// 뒤집기 전 카드 크기.
    private static let frontScale: CGFloat = 0.96
    /// 카드 높이.
    private static let cardHeight: CGFloat = 320
    /// 제목이 커지기 전 크기.
    private static let titleStartScale: CGFloat = 0.6
    /// 카드 그림자.
    private static let shadowRadius: CGFloat = 35
    private static let shadowY: CGFloat = 25
    private static let shadowOpacity: Double = 0.6

    let item: FeelingStepModel.Item
    let onChooseEmotion: () -> Void

    /// 띄울 때 고른 움직임 모양. 동작 줄이기면 흐려짐.
    @State private var style = LifeMomentView.resolved(reduceMotion: DSMotion.isReduced)
    @State private var isDim = false
    @State private var isFlipped = false
    @State private var isBurst = false
    @State private var isTitleShown = false
    @State private var isShining = false
    /// 조각이 터질 때 떨림 차례. 바뀔 때마다 `burstFeedback`이 한 번 울린다.
    @State private var burstTick = 0

    var body: some View {
        ZStack {
            DSColor.night
                .opacity(isDim ? Self.dimOpacity : Self.veilOpacity)
                .ignoresSafeArea()

            VStack(spacing: DSSpacing.s6) {
                titleBlock
                    .padding(.top, Self.titleTop)
                ZStack {
                    LifeMomentPieces(isBurst: isBurst)
                    card
                }
                .frame(height: Self.cardHeight)
                Spacer(minLength: DSSpacing.s4)
                VStack(spacing: DSSpacing.s3) {
                    Text(.feelingLifeMomentKeep)
                        .dsTextStyle(.stageDetail)
                        .foregroundStyle(DSColor.inkSecondary)
                    Button(action: onChooseEmotion) {
                        Text(Self.chooseEmotionTitle)
                            .dsTextStyle(.stageButton)
                    }
                    .dsPrimary(fullWidth: true, tint: Self.titleColor)
                }
                .opacity(isTitleShown ? 1 : 0)
                // 연출이 끝나 보이기 전에는 눌리지 않는다.
                .allowsHitTesting(isTitleShown)
            }
            .padding(.horizontal, DSSpacing.s6)
            .padding(.bottom, DSSpacing.s3)
        }
        .sensoryFeedback(trigger: burstTick) { _, tick in Self.burstFeedback(tick: tick) }
        .task { await play() }
    }

    private var titleBlock: some View {
        VStack(spacing: DSSpacing.s1) {
            Text(.feelingLifeMomentEyebrow)
                .dsTextStyle(.stageMeta)
                .foregroundStyle(DSColor.inkSecondary)
            Text(Self.title)
                .dsTextStyle(.lifeTitle)
                .foregroundStyle(Self.titleColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .scaleEffect(isTitleShown || style == .fade ? 1 : Self.titleStartScale)
        .opacity(isTitleShown ? 1 : 0)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// 앞면은 지금 장의 문장 카드, 뒷면은 금색 테두리의 검은 카드. 뒤집기가 끝나면 뒷면만 보인다.
    private var card: some View {
        ZStack {
            LifeMomentCardFace(item: item, isBack: false)
                .opacity(isFlipped ? 0 : 1)
            LifeMomentCardFace(item: item, isBack: true)
                .overlay { shine }
                // 뒤집혀 보이는 면이라 미리 반 바퀴 돌려 둔다.
                .rotation3DEffect(.degrees(style == .fade ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                .opacity(isFlipped ? 1 : 0)
        }
        .shadow(
            color: DSColor.night.opacity(isFlipped ? Self.shadowOpacity : 0), radius: Self.shadowRadius,
            y: Self.shadowY
        )
        .rotation3DEffect(.degrees(isFlipped && style == .flip ? 180 : 0), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
        .scaleEffect(isFlipped || style == .fade ? 1 : Self.frontScale)
        .accessibilityElement(children: .combine)
    }

    /// 카드 위를 비스듬히 지나가는 금빛 줄.
    private var shine: some View {
        GeometryReader { proxy in
            LinearGradient(
                colors: [.clear, Self.titleColor.opacity(0.35), .clear], startPoint: .leading, endPoint: .trailing
            )
            .frame(width: proxy.size.width * 0.5)
            .rotationEffect(.degrees(20))
            .offset(x: isShining ? proxy.size.width * 1.3 : -proxy.size.width * 0.8)
        }
        .clipShape(.rect(cornerRadius: DSRadius.xl))
        .opacity(isShining ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func play() async {
        switch style {
        case .fade:
            // 움직임 없이 검은 카드와 제목이 한 번에 흐려지며 나타난다. 떨림은 그대로 울린다.
            DSMotion.perform {
                isDim = true
                isFlipped = true
                isTitleShown = true
            }
            await rumble()
        case .flip:
            try? await Task.sleep(for: Self.startDelay)
            DSMotion.perform(DSMotion.dim) { isDim = true }
            try? await Task.sleep(for: Self.flipDelay)
            DSMotion.perform(DSMotion.flip) { isFlipped = true }
            try? await Task.sleep(for: Self.burstDelay)
            DSMotion.perform(DSMotion.burst) { isBurst = true }
            await rumble()
            DSMotion.perform(DSMotion.popLarge) { isTitleShown = true }
            DSMotion.perform(DSMotion.shine) { isShining = true }
        }
    }

    /// 묵직하게 한 번, 이어서 잦아드는 떨림.
    private func rumble() async {
        burstTick = 1
        for _ in 0..<Self.burstTicks {
            try? await Task.sleep(for: Self.burstInterval)
            burstTick += 1
        }
    }
}

/// 인생문장 카드 한 면. 앞면은 흰 종이 카드에 문장만, 뒷면은 짙은 초록 검정 바탕·금색 테두리에 날짜와 "인생 문장." 글자.
private struct LifeMomentCardFace: View {
    let item: FeelingStepModel.Item
    let isBack: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            Text(verbatim: "\u{201C}\(item.text)\u{201D}")
                .sentenceStyle(.stageCard)
                .foregroundStyle(DSColor.ink)
                .minimumScaleFactor(0.5)
                .accessibilityLabel(item.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            if isBack {
                HStack(alignment: .bottom) {
                    Text(Date.now, format: .dateTime.year().month().day())
                        .dsTextStyle(.lifeDate)
                        .foregroundStyle(DSColor.inkSecondary)
                    Spacer()
                    Text(.feelingLifeMomentMark)
                        .dsTextStyle(.lifeMark)
                        .foregroundStyle(DSColor.ink)
                        .multilineTextAlignment(.trailing)
                        // 큰 글자에서도 두 줄 글자는 자르지 않고, 날짜가 줄어든다.
                        .fixedSize()
                        .layoutPriority(1)
                        .accessibilityHidden(true)
                }
            }
        }
        .padding(DSSpacing.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(isBack ? DSColor.lifeCardBack : DSColor.surface, in: .rect(cornerRadius: DSRadius.xl))
        .overlay {
            if isBack {
                RoundedRectangle(cornerRadius: DSRadius.xl)
                    .stroke(LifeMomentView.border, lineWidth: LifeMomentView.borderWidth)
            }
        }
        // 앞면은 검은 장 위의 흰 종이 카드라 밝은 색 모드 토큰(흰 면, 짙은 글자)을 쓴다.
        .environment(\.colorScheme, isBack ? .dark : .light)
    }
}

/// 카드 뒤에서 사방으로 터지는 조각 22개. 터지면 날아가며 사라진다.
private struct LifeMomentPieces: View {
    private struct Piece: Identifiable {
        let id: Int
        let offset: CGSize
        let spin: Double
        let color: Color
        let size: CGSize
    }

    private static let count = 22
    private static let colors: [Color] = [DSColor.lifeGold, DSColor.brand, DSColor.ink, DSColor.lifeGoldLine]
    private static let cornerRadius: CGFloat = 2

    /// 화면을 다시 찍어도 같은 모양이 나오게 조각 번호로 정한 흩어짐.
    private static let pieces: [Piece] = (0..<count).map { index in
        let wobble = Double((index * 7) % 5 - 2) * 0.1
        let angle = Double(index) / Double(count) * .pi * 2 + wobble
        let distance = 170 + CGFloat((index * 37) % 130)
        let spin = Double((index * 53) % 640 - 320)
        let width = 7 + CGFloat((index * 3) % 6)
        let height = 10 + CGFloat((index * 5) % 7)
        return Piece(
            id: index, offset: CGSize(width: cos(angle) * distance, height: sin(angle) * distance), spin: spin,
            color: colors[index % colors.count], size: CGSize(width: width, height: height))
    }

    let isBurst: Bool

    var body: some View {
        ZStack {
            ForEach(Self.pieces) { piece in
                RoundedRectangle(cornerRadius: Self.cornerRadius)
                    .fill(piece.color)
                    .frame(width: piece.size.width, height: piece.size.height)
                    .rotationEffect(.degrees(isBurst ? piece.spin : 0))
                    .offset(isBurst ? piece.offset : .zero)
                    .opacity(isBurst ? 0 : 1)
            }
        }
        .accessibilityHidden(true)
    }
}
