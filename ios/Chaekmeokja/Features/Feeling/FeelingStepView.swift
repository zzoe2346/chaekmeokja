import APIClient
import DesignSystem
import SwiftUI

/// 울림 장(SEO-275, SEO-284). 되짚어 보기를 마친 뒤 방금 확정한 문장마다 한 장. 검은 바탕에 큰 문장, 오른쪽 빛 기둥.
/// 기둥을 끄는 동안 손가락을 따라 단계 이름과 뜻, 문장 단어의 밝기, 아래 빛이 바뀌고, 놓으면 감정 칩과 다음 버튼이 나타난다.
/// 한 줄 감상은 여기서 쓰지 않는다(문장 상세 "내 감상"). 모양과 움직임은 시제품(`FlowPrototypeView`의 `HoldFeelingStage`)을 따른다.
///
/// 세션 흐름에서 이 장만 검은 바탕이다(`.claude/rules/ios.md` "세션 네 단계"). 검은 바탕 위에서 토큰이 어두운 값을 쓰게
/// 색 모드를 어둡게 고정한다.
struct FeelingStepView: View {
    /// 바탕. 화면 모드와 상관없이 검정. 그 위에 천천히 흐르는 그라디언트가 깔린다.
    static let background: Color = DSColor.night
    /// 이 장의 색 모드. 바탕이 검정이라 글자와 부품은 어두운 모드 값을 쓴다.
    static let colorScheme: ColorScheme = .dark

    /// 단계 이름 색. 인생문장이면 금색.
    static func nameColor(isLife: Bool) -> Color { isLife ? DSColor.lifeGold : DSColor.ink }
    /// 다음 버튼 면 색. 인생문장이면 금색.
    static func nextTint(isLife: Bool) -> Color { isLife ? DSColor.lifeGold : DSColor.action }
    /// 아래에서 차오르는 빛 색. 인생문장이면 금색.
    static func glowTint(isLife: Bool) -> Color { isLife ? DSColor.lifeGold : DSColor.brand }

    /// 아래에서 차오르는 빛의 크기.
    private static let glowSize: CGFloat = 560
    private static let glowRadius: CGFloat = 260

    @State private var model: FeelingStepModel

    init(model: FeelingStepModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        ZStack {
            if model.phase == .loading {
                DSLoadingState()
            } else if let item = model.currentItem, let editor = model.editor {
                FeelingStepCard(model: model, item: item, editor: editor)
                    // 장마다 새 뷰로 두어 기둥이 새로 시작하고, 새 장이 옆에서 밀려 들어온다.
                    .id(item.id)
                    .transition(DSTransition.page(forward: true))
                    // 인생문장 순간이 덮인 동안 아래 장은 VoiceOver에서도 가린다.
                    .accessibilityHidden(model.lifeMoment != nil)
            }
            if let moment = model.lifeMoment {
                // 인생문장 순간(SEO-277). 장 위에 덮이고, 닫으면 같은 장의 칩 화면이 그대로 있다.
                LifeMomentView(item: moment) { model.closeLifeMoment() }
                    .contentShape(.rect)
                    .transition(DSTransition.fade)
                    .zIndex(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 빛은 화면보다 커서 바탕에 둔다. 앞에 두면 화면 폭을 넓혀 글이 옆으로 밀린다.
        .background { backdrop }
        .background(Self.background)
        .environment(\.colorScheme, Self.colorScheme)
        .sensoryFeedback(.success, trigger: model.releaseFeedbackCount) { _, new in new > 0 }
        // 다음 장으로 넘길 때 부드럽게 한 번.
        .sensoryFeedback(.impact(flexibility: .soft), trigger: model.index)
        .task { await model.onAppear() }
    }

    /// 천천히 흐르는 바탕과 아래에서 차오르는 빛. 빛은 끌어올린 만큼 커지고 짙어진다. 인생문장은 금색.
    private var backdrop: some View {
        ZStack {
            DSDriftClock { drift in
                let wobble = Float(drift)
                MeshGradient(
                    width: 3, height: 3,
                    points: [
                        [0, 0], [0.5, 0], [1, 0],
                        [0, 0.5], [0.5 + wobble, 0.55 - wobble], [1, 0.5],
                        [0, 1], [0.5 - wobble, 1], [1, 1],
                    ],
                    colors: DSColor.nightFlow
                )
            }
            RadialGradient(
                colors: [Self.glowTint(isLife: model.isLifeLevel), .clear], center: .center, startRadius: 0,
                endRadius: Self.glowRadius
            )
            .frame(width: Self.glowSize, height: Self.glowSize)
            .scaleEffect(model.glowScale)
            .opacity(model.glowOpacity)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .offset(y: Self.glowSize / 2)
            .dsAnimation(DSMotion.settle, value: model.pillarSelection)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}

/// 울림 장 한 장. 위에 몇 번째 장, 큰 문장, 아래 왼쪽 단계 이름·뜻·칩, 오른쪽 빛 기둥, 맨 아래 다음과 건너뛰기.
private struct FeelingStepCard: View {
    /// 단계 이름이 칸보다 길 때 줄이는 한도.
    private static let nameMinimumScale: CGFloat = 0.6
    /// 빛 기둥 높이. 감정 칩이 나오면 칩 자리를 내주려고 줄어든다.
    private static let pillarHeight: CGFloat = DSLightPillar.defaultHeight
    private static let pillarHeightWithChips: CGFloat = 250

    let model: FeelingStepModel
    let item: FeelingStepModel.Item
    let editor: FeelingEditor

    var body: some View {
        // 큰 글자에서 한 화면에 다 들어가지 않을 때만 스크롤로 감싼다. 들어가면 기둥 끌기가 스크롤과 겹치지 않는다.
        ViewThatFits(in: .vertical) {
            page
            ScrollView { page }
        }
        .dsBottomBar(animating: model.showsNextButton) {
            if model.showsNextButton {
                Button {
                    model.next()
                } label: {
                    Text(model.nextButtonTitle)
                        .dsTextStyle(.stageButton)
                }
                .dsPrimary(fullWidth: true, tint: FeelingStepView.nextTint(isLife: model.isLifeLevel))
                .dsAnimation(value: model.isLifeLevel)
                .transition(DSTransition.lift)
            } else {
                Text(.feelingStepHint)
                    .dsTextStyle(.stageHint)
                    .foregroundStyle(DSColor.inkSecondary)
                    .transition(DSTransition.fade)
            }
            Button(String(localized: .feelingStepSkip)) { model.skip() }
                .dsText()
        }
        // 감상 저장 실패는 알림창이 아니라 아래 띠(SEO-230).
        .dsToast(editor.isErrorPresented ? editor.error : nil) { editor.isErrorPresented = false }
    }

    private var page: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            Text(model.progressText)
                .dsTextStyle(.stageMeta)
                .foregroundStyle(DSColor.inkSecondary)

            sentence
                .padding(.top, DSSpacing.s5)

            Spacer(minLength: DSSpacing.s2)

            HStack(alignment: .bottom, spacing: DSSpacing.s4) {
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    levelTitle
                    Text(model.levelMeaning ?? String(localized: .feelingStepPromptDetail))
                        .dsTextStyle(.stageDetail)
                        .foregroundStyle(DSColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.showsEmotions {
                        chips
                            .padding(.top, DSSpacing.s3)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsAnimation(DSMotion.pop, value: model.displayedLevel)
                .dsAnimation(DSMotion.settle, value: model.showsEmotions)

                DSLightPillar(
                    levels: model.levels,
                    selection: Binding(get: { model.pillarSelection }, set: { _ in }),
                    copy: FeelingCopy.sliderCopy,
                    height: model.showsEmotions ? Self.pillarHeightWithChips : Self.pillarHeight
                ) { release in
                    Task { await model.release(release) }
                } onTrack: { tracking in
                    model.track(tracking)
                }
                .dsAnimation(DSMotion.settle, value: model.showsEmotions)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.top, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s3)
    }

    /// 큰 문장. 끌어올린 만큼 앞 단어부터 밝아지고(인생문장이면 금빛) 나머지는 흐리다.
    private var sentence: some View {
        Text(Self.attributed(model.sentenceWords))
            .sentenceStyle(.stage)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentTransition(.interpolate)
            .dsAnimation(DSMotion.press, value: model.sentenceWords)
            .accessibilityLabel(item.text)
    }

    /// 단계 이름. 고르기 전에는 "끌어올려 보세요". 바뀔 때마다 튀어 오른다.
    private var levelTitle: some View {
        Group {
            if let name = model.levelName {
                Text(name)
                    .dsTextStyle(.levelName)
            } else {
                Text(.feelingStepPrompt)
                    .dsTextStyle(.levelPrompt)
            }
        }
        .foregroundStyle(FeelingStepView.nameColor(isLife: model.isLifeLevel))
        // 단계 이름은 한 줄로 줄여 보인다.
        .lineLimit(1)
        .minimumScaleFactor(Self.nameMinimumScale)
        .id(model.levelName)
        .transition(DSTransition.pop)
    }

    private var chips: some View {
        DSFlowLayout(spacing: DSSpacing.s2) {
            ForEach(Array(model.emotionChoices.enumerated()), id: \.element) { offset, emotion in
                FeelingStepChip(
                    title: FeelingCopy.emotionTitle(emotion), isOn: model.isEmotionOn(emotion),
                    tint: FeelingStepView.glowTint(isLife: model.isLifeLevel)
                ) {
                    Task { await model.toggleEmotion(emotion) }
                }
                .dsPopIn(index: offset)
            }
        }
    }

    private static func attributed(_ words: [FeelingStepModel.Word]) -> AttributedString {
        var result = AttributedString()
        for (offset, word) in words.enumerated() {
            let open = offset == 0 ? "\u{201C}" : ""
            let close = offset == words.count - 1 ? "\u{201D}" : " "
            var part = AttributedString(open + word.text + close)
            part.foregroundColor =
                switch word.tone {
                case .dim: DSColor.nightDimInk
                case .lit: DSColor.ink
                case .gold: DSColor.lifeGoldInk
                }
            result += part
        }
        return result
    }
}

/// 울림 장의 감정 칩. 고르면 그 장의 색(민트, 인생문장이면 금색)으로 꽉 차고 통통 커진다.
/// 문장 상세의 칩(`DSChip`)과 달리 검은 바탕 위 연출이라 시제품 모양을 따른다.
private struct FeelingStepChip: View {
    private static let height: CGFloat = 40
    private static let onScale: CGFloat = 1.08
    private static let offOpacity: Double = 0.85

    let title: String
    let isOn: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .dsTextStyle(.chip)
                .foregroundStyle(isOn ? DSColor.onBrand : DSColor.ink)
                .padding(.horizontal, DSSpacing.s4 - DSSpacing.s1 / 2)
                .frame(minHeight: Self.height)
                .background(isOn ? tint : DSColor.surface.opacity(Self.offOpacity), in: .capsule)
                .overlay(Capsule().strokeBorder(isOn ? .clear : DSColor.separator, lineWidth: DSStroke.regular))
                .contentShape(.capsule)
        }
        .buttonStyle(.plain)
        .scaleEffect(isOn ? Self.onScale : 1)
        .dsAnimation(DSMotion.popPress, value: isOn)
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}
