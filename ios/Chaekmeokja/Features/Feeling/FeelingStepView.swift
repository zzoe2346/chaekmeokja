import APIClient
import DesignSystem
import SwiftUI

/// 울림 장(SEO-275, SEO-284). 되짚어 보기를 마친 뒤 방금 확정한 문장마다 한 장. 검은 바탕에 큰 문장, 오른쪽 빛 기둥.
/// 기둥을 끄는 동안 손가락을 따라 단계 이름과 뜻, 문장 단어의 밝기, 아래 빛이 바뀌고, 놓으면 감정 칩, 한 줄 감상 칸,
/// 다음 버튼이 나타난다. 한 줄 감상은 쓰지 않아도 넘어간다. 마지막 단계(인생문장)를 놓으면 금색과 묵직한 떨림만 있고
/// 따로 카드를 띄우지 않는다. 모양과 움직임은 시제품(`FlowPrototypeView`의 `HoldFeelingStage`)을 따른다.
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

    /// 인생문장을 놓았을 때의 떨림. 1은 묵직하게 한 번, 2부터는 잦아드는 딱딱한 떨림(`lifeTicks`번).
    static func lifeFeedback(tick: Int) -> SensoryFeedback? {
        guard tick > 0 else { return nil }
        if tick == 1 { return .impact(weight: .heavy, intensity: 1) }
        let fading = max(lifeFadeFloor, lifeFadeStart - Double(tick - 2) * lifeFadeStep)
        return .impact(flexibility: .rigid, intensity: fading)
    }

    /// 아래에서 차오르는 빛의 크기.
    private static let glowSize: CGFloat = 560
    private static let glowRadius: CGFloat = 260
    /// 잦아드는 떨림의 횟수와 간격, 첫 세기, 한 번마다 줄어드는 세기, 가장 약한 세기.
    private static let lifeTicks = 7
    private static let lifeTickInterval: Duration = .milliseconds(55)
    private static let lifeFadeStart: Double = 0.9
    private static let lifeFadeStep: Double = 0.11
    private static let lifeFadeFloor: Double = 0.2

    @State private var model: FeelingStepModel
    /// 인생문장 떨림 차례. 바뀔 때마다 `lifeFeedback`이 한 번 울린다.
    @State private var lifeTick = 0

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
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // 빛은 화면보다 커서 바탕에 둔다. 앞에 두면 화면 폭을 넓혀 글이 옆으로 밀린다.
        .background { backdrop }
        .background(Self.background)
        .environment(\.colorScheme, Self.colorScheme)
        .sensoryFeedback(.success, trigger: model.releaseFeedbackCount) { _, new in new > 0 }
        .sensoryFeedback(trigger: lifeTick) { _, tick in Self.lifeFeedback(tick: tick) }
        .task(id: model.lifeFeedbackCount) { await rumble() }
        // 다음 장으로 넘길 때 부드럽게 한 번.
        .sensoryFeedback(.impact(flexibility: .soft), trigger: model.index)
        .task { await model.onAppear() }
    }

    /// 인생문장을 놓으면 묵직하게 한 번, 이어서 잦아드는 떨림. 처음 뜰 때(횟수 0)는 울리지 않는다.
    private func rumble() async {
        guard model.lifeFeedbackCount > 0 else { return }
        lifeTick = 1
        for _ in 0..<Self.lifeTicks {
            try? await Task.sleep(for: Self.lifeTickInterval)
            lifeTick += 1
        }
        lifeTick = 0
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

    /// 한 줄 감상 칸의 스크롤 위치 이름.
    private static let memoAnchor = "memo"

    let model: FeelingStepModel
    let item: FeelingStepModel.Item
    let editor: FeelingEditor
    /// 한 줄 감상 칸 모양. 장을 열 때 한 번 읽는다.
    @State private var memoStyle = FeelingMemoStyle.current()
    @FocusState private var isMemoFocused: Bool
    @State private var isMemoSheetShown = false
    /// 장이 화면보다 커서 스크롤해야 하는지(큰 글자, 늘어난 감상 칸).
    @State private var overflows = false
    @Environment(\.scenePhase) private var scenePhase

    /// B(쓰기 모드)에서 쓰는 중이면 기둥과 칩, 다음 버튼을 거두고 문장과 칸만 남긴다.
    private var isWriting: Bool { memoStyle == .focus && isMemoFocused }

    var body: some View {
        // 장은 스크롤 화면 하나로 둔다. 높이에 따라 다른 화면으로 바꾸면 키보드가 올라올 때 칸이 다시 만들어져
        // 포커스가 풀린다. 스크롤은 넘칠 때와 쓰는 중에만 켜서, 평소에는 기둥 끌기가 스크롤과 겹치지 않는다.
        GeometryReader { proxy in
            ScrollViewReader { reader in
                ScrollView {
                    page
                        .frame(minHeight: proxy.size.height)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollDisabled(!(overflows || isMemoFocused))
                .scrollDismissesKeyboard(.interactively)
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentSize.height > geometry.containerSize.height + 1
                } action: { _, overflow in
                    overflows = overflow
                }
                .onChange(of: isMemoFocused) { _, focused in
                    if focused {
                        DSMotion.perform { reader.scrollTo(Self.memoAnchor, anchor: .bottom) }
                    } else {
                        Task { await model.saveMemo() }
                    }
                }
            }
        }
        .dsBottomBar(animating: model.showsNextButton || isMemoFocused) {
            if isMemoFocused {
                // 쓰는 중에는 다음 버튼 대신 키보드를 내리는 글자 버튼만.
                Button(String(localized: .captureDone)) { isMemoFocused = false }
                    .dsText()
                    .transition(DSTransition.fade)
            } else {
                bottomButtons
            }
        }
        .dsAnimation(DSMotion.settle, value: isWriting)
        // 쓰는 중에 앱을 내리면 그때까지 쓴 것을 저장한다.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { Task { await model.saveMemo() } }
        }
        .sheet(isPresented: $isMemoSheetShown, onDismiss: { Task { await model.saveMemo() } }) {
            FeelingMemoSheet(model: model, sentence: item.text)
        }
        // 감상 저장 실패는 알림창이 아니라 아래 띠(SEO-230).
        .dsToast(editor.isErrorPresented ? editor.error : nil) { editor.isErrorPresented = false }
    }

    @ViewBuilder
    private var bottomButtons: some View {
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

    private var page: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            Text(model.progressText)
                .dsTextStyle(.stageMeta)
                .foregroundStyle(DSColor.inkSecondary)

            sentence
                .padding(.top, DSSpacing.s5)

            Spacer(minLength: DSSpacing.s2)

            if !isWriting {
                levelRow
                    .transition(DSTransition.fade)
            }

            // 칸은 쓰기 모드에서도 같은 자리에 둔다. 자리가 바뀌면 칸이 다시 만들어져 포커스가 풀린다.
            if model.showsMemo {
                memoArea
                    .id(Self.memoAnchor)
                    .transition(DSTransition.fade)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.top, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s3)
    }

    /// 단계 이름·뜻·칩과 오른쪽 빛 기둥.
    private var levelRow: some View {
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

    /// 한 줄 감상. A·B는 바로 쓰는 칸, C는 누르면 쓰기 시트가 올라오는 미리보기.
    @ViewBuilder
    private var memoArea: some View {
        switch memoStyle {
        case .inline:
            FeelingStepMemoField(model: model, isFocused: $isMemoFocused, lines: 1...6)
        case .focus:
            FeelingStepMemoField(model: model, isFocused: $isMemoFocused, lines: isWriting ? 4...12 : 1...3)
        case .sheet:
            FeelingStepMemoPreview(memo: model.editor?.value.memo ?? "") { isMemoSheetShown = true }
        }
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

/// 울림 장 한 줄 감상 칸의 겉모양. 검은 바탕 위 흐린 면과 가는 테두리.
private struct FeelingMemoBox: ViewModifier {
    private static let fillOpacity: Double = 0.85

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.surface.opacity(Self.fillOpacity), in: .rect(cornerRadius: DSRadius.lg))
            .overlay(
                RoundedRectangle(cornerRadius: DSRadius.lg)
                    .strokeBorder(DSColor.separator, lineWidth: DSStroke.regular)
            )
    }
}

/// 울림 장의 한 줄 감상 칸(A·B). 놓은 뒤 칩 아래에 보이고, 쓰지 않아도 다음으로 간다.
/// 쓰는 만큼 아래로 늘어나고 `lines`의 끝에서 멈춘 뒤 칸 안에서 스크롤된다. 저장은 화면(포커스가 빠질 때, 앱을 내릴 때)과
/// 모델(다음, 건너뛰기)이 한다.
private struct FeelingStepMemoField: View {
    let model: FeelingStepModel
    let isFocused: FocusState<Bool>.Binding
    let lines: ClosedRange<Int>

    var body: some View {
        TextField(
            String(localized: .feelingStepMemoPlaceholder),
            text: Binding(get: { model.editor?.value.memo ?? "" }, set: { model.setMemo($0) }),
            axis: .vertical
        )
        .lineLimit(lines)
        .dsTextStyle(.body)
        .foregroundStyle(DSColor.ink)
        .focused(isFocused)
        .modifier(FeelingMemoBox())
        .accessibilityLabel(String(localized: .feelingMemoTitle))
    }
}

/// 울림 장의 한 줄 감상 미리보기(C). 누르면 쓰기 시트가 올라온다. 쓴 글이 있으면 세 줄까지 보인다.
private struct FeelingStepMemoPreview: View {
    private static let previewLines = 3

    let memo: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(memo.isEmpty ? String(localized: .feelingStepMemoPlaceholder) : memo)
                .dsTextStyle(.body)
                .foregroundStyle(memo.isEmpty ? DSColor.inkSecondary : DSColor.ink)
                .lineLimit(Self.previewLines)
                .multilineTextAlignment(.leading)
                .modifier(FeelingMemoBox())
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(String(localized: .feelingMemoTitle))
        .accessibilityValue(memo)
    }
}

/// 한 줄 감상 쓰기 시트(C). 위에 문장, 아래 칸. 열리면 바로 쓸 수 있고 "완료"나 내려 닫으면 저장한다.
private struct FeelingMemoSheet: View {
    let model: FeelingStepModel
    let sentence: String
    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s4) {
            HStack {
                Spacer()
                Button(String(localized: .captureDone)) { dismiss() }
                    .dsText()
            }
            Text(verbatim: "\u{201C}\(sentence)\u{201D}")
                .sentenceStyle(.body)
                .foregroundStyle(DSColor.inkSecondary)
                .lineLimit(3)
            TextField(
                String(localized: .feelingStepMemoPlaceholder),
                text: Binding(get: { model.editor?.value.memo ?? "" }, set: { model.setMemo($0) }),
                axis: .vertical
            )
            .lineLimit(5...)
            .dsTextStyle(.body)
            .foregroundStyle(DSColor.ink)
            .focused($isFocused)
            .accessibilityLabel(String(localized: .feelingMemoTitle))
            Spacer(minLength: 0)
        }
        .padding(DSSpacing.s6)
        .presentationDetents([.medium, .large])
        .presentationBackground(DSColor.surface)
        .environment(\.colorScheme, FeelingStepView.colorScheme)
        .onAppear { isFocused = true }
    }
}
