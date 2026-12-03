import APIClient
import DesignSystem
import SwiftUI

/// 울림 장(SEO-275). 되짚어 보기를 마친 뒤 방금 확정한 문장마다 한 장. 검은 바탕에 큰 문장, 오른쪽 빛 기둥.
/// 기둥을 놓으면 그 단계 이름과 뜻, 감정 칩, 다음 버튼이 나타난다. 한 줄 감상은 여기서 쓰지 않는다(문장 상세 "내 감상").
///
/// 세션 흐름에서 이 장만 검은 바탕이다(`.claude/rules/ios.md` "세션 네 단계"). 검은 바탕 위에서 토큰이 어두운 값을 쓰게
/// 색 모드를 어둡게 고정한다.
struct FeelingStepView: View {
    /// 바탕. 화면 모드와 상관없이 검정.
    static let background: Color = DSColor.night
    /// 이 장의 색 모드. 바탕이 검정이라 글자와 부품은 어두운 모드 값을 쓴다.
    static let colorScheme: ColorScheme = .dark

    /// 기둥을 끝까지 올렸을 때 아래에서 차오르는 빛의 크기와 짙기.
    private static let glowSize: CGFloat = 560
    private static let glowMinScale: CGFloat = 0.35
    private static let glowMaxOpacity: Double = 0.45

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
        .background { glow }
        .background(Self.background)
        .environment(\.colorScheme, Self.colorScheme)
        .sensoryFeedback(.success, trigger: model.lifeMomentFeedbackCount) { _, new in new > 0 }
        .task { await model.onAppear() }
    }

    /// 아래에서 차오르는 빛. 놓은 단계만큼 커지고 짙어진다. 마지막 단계(인생문장)는 금색.
    private var glow: some View {
        let count = max(model.levels.count, 1)
        let progress = CGFloat(model.pillarSelection ?? 0) / CGFloat(count)
        let tint = model.pillarSelection == count ? DSColor.lifeGoldLine : DSColor.brand
        return RadialGradient(colors: [tint, .clear], center: .center, startRadius: 0, endRadius: Self.glowSize / 2)
            .frame(width: Self.glowSize, height: Self.glowSize)
            .scaleEffect(Self.glowMinScale + progress)
            .opacity(Self.glowMaxOpacity * progress)
            .frame(maxHeight: .infinity, alignment: .bottom)
            .offset(y: Self.glowSize / 2)
            .dsAnimation(value: model.pillarSelection)
            .ignoresSafeArea()
            .allowsHitTesting(false)
    }
}

/// 울림 장 한 장. 위에 몇 번째 장, 큰 문장, 아래 왼쪽 단계 이름·뜻·칩, 오른쪽 빛 기둥, 맨 아래 다음과 건너뛰기.
private struct FeelingStepCard: View {
    /// 단계 이름이 칸보다 길 때 줄이는 한도.
    private static let nameMinimumScale: CGFloat = 0.5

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
                Button(model.nextButtonTitle) { model.next() }
                    .dsPrimary(fullWidth: true)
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
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.inkSecondary)

            Text(item.text)
                .sentenceStyle(SentenceLength.tier(item.text).style)
                .foregroundStyle(DSColor.ink)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Spacer(minLength: DSSpacing.s4)

            HStack(alignment: .bottom, spacing: DSSpacing.s4) {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Text(model.levelName ?? String(localized: .feelingStepPrompt))
                        .dsTextStyle(.number)
                        .foregroundStyle(DSColor.ink)
                        // 가장 큰 글자에서도 단계 이름은 한 줄로 줄여 보인다.
                        .lineLimit(1)
                        .minimumScaleFactor(Self.nameMinimumScale)
                        .id(model.levelName)
                        .transition(DSTransition.rise)
                    Text(model.levelMeaning ?? String(localized: .feelingStepPromptDetail))
                        .dsTextStyle(.body)
                        .foregroundStyle(DSColor.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if model.showsEmotions {
                        chips
                            .padding(.top, DSSpacing.s3)
                            .transition(DSTransition.rise)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .dsAnimation(value: model.levelName)
                .dsAnimation(value: model.showsEmotions)

                DSLightPillar(
                    levels: model.levels,
                    selection: Binding(get: { model.pillarSelection }, set: { _ in }),
                    copy: FeelingCopy.sliderCopy
                ) { release in
                    Task { await model.release(release) }
                }
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.top, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s4)
    }

    private var chips: some View {
        DSFlowLayout(spacing: DSSpacing.s2) {
            ForEach(model.emotionChoices, id: \.self) { emotion in
                DSChip(FeelingCopy.emotionTitle(emotion), kind: .choice(isOn: model.isEmotionOn(emotion))) {
                    Task { await model.toggleEmotion(emotion) }
                }
            }
        }
        .dsAnimation(DSMotion.press, value: editor.value.emotions)
    }
}
