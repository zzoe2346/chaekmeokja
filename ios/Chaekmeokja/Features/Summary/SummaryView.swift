import DesignSystem
import SwiftUI

/// 독서 완료 요약(S11, `v2-Summary`). 닫기 버튼은 없고 "마치기"가 나가는 길이다.
/// 요약을 받으면 위로 한 장씩 넘기는 결산 장(SEO-278)을 시제품(`FlowPrototypeView` WrapStage)대로 그린다.
struct SummaryView: View {
    @State private var model: SummaryModel

    init(model: SummaryModel) {
        _model = State(initialValue: model)
    }

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                // 불러오는 동안은 가운데 로딩만. 마치기는 내용과 함께 나타난다.
                DSLoadingState()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(DSColor.bg)
            case .failed, .notFound:
                ScrollView {
                    LoadFailedState(title: model.statusTitle ?? "") { Task { await model.retry() } }
                        .padding(.horizontal, DSSpacing.s4)
                        .padding(.top, DSSpacing.s8)
                }
                // 실패 중에도 나갈 수 있다(갇히지 않게).
                .dsBottomBar { confirmButton }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(DSColor.bg)
            case .loaded:
                SummaryWrap(model: model)
            }
        }
        .dsPhaseTransition(model.phase)
        .task { await model.onAppear() }
        // 요약이 처음 뜰 때 한 번(SEO-232).
        .sensoryFeedback(.success, trigger: model.successFeedbackCount) { _, new in new > 0 }
        // 요약의 "마치기"로 뜨는 끝 시트 하나(알림 묻기, SEO-208). 아래로 밀어 닫으면 닫기와 같고,
        // 세션 화면은 시트가 다 닫힌 뒤 닫는다(ADR 0039).
        .sheet(
            isPresented: Binding(
                get: { model.isEndSheetPresented },
                set: { if !$0 { Task { await model.dismissEndSheet() } } }),
            onDismiss: model.endSheetDidDismiss
        ) {
            SessionEndSheet(model: model)
        }
    }

    /// 불러오지 못했을 때의 "마치기". 결산 장의 "마치기"는 장 색을 따르는 캡슐이다(`SummaryWrap`).
    private var confirmButton: some View {
        Button(SummaryModel.confirmTitle) { model.confirm() }
            .dsPrimary(fullWidth: true)
    }
}

// MARK: - 결산 장

/// 장마다 바탕과 글자색. 결산 장은 화면 모드와 상관없이 밝은 모드 값으로 그린다(시제품과 같은 색).
/// 이 흐름에서만 색·검은 바탕을 쓴다(`ios.md` "세션 네 단계").
extension SummaryModel.WrapPage {
    /// 장 바탕. 초록 → 먹색 → 검정 → 금색.
    fileprivate var paper: Color {
        switch self {
        case .time: DSColor.brand
        case .levels: DSColor.ink
        case .life: DSColor.night
        case .actions: DSColor.lifeGold
        }
    }

    /// 장 위 글자와 진행 막대, "마치기" 캡슐 색. 짙은 장은 흰색, 금색 장은 먹색.
    fileprivate var ink: Color {
        self == .actions ? DSColor.ink : DSColor.wrapOnDark
    }
}

/// 위로 한 장씩 넘기는 결산(SEO-278). 위에 진행 막대, 아래에 넘김 안내와 "마치기" 캡슐이 늘 있다.
/// 장 바탕은 상태 표시줄 칸까지 덮는다. 장 안 내용이 화면보다 길면 그 장이 길어지고, 장 끝까지 읽은 뒤 넘어간다.
private struct SummaryWrap: View {
    let model: SummaryModel

    /// 지금 장의 막대가 자라고 카드가 떠올랐는지. 장을 넘기면 다시 접혔다가 자란다(시제품과 같음).
    @State private var grown = false
    /// 장마다 잰 높이. 긴 장 안에서 멈추게 넘김(`WrapPaging`)이 쓴다.
    @State private var heights: [SummaryModel.WrapPage: CGFloat] = [:]

    private var current: SummaryModel.WrapPage { model.currentPage ?? .time }
    private var isLast: Bool { model.wrapPages.last == current }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                VStack(spacing: 0) {
                    ForEach(model.wrapPages, id: \.self) { page in
                        pageContent(page)
                            .foregroundStyle(page.ink)
                            .padding(.horizontal, DSSpacing.s6)
                            .padding(.top, DSWrapLayout.pageTop)
                            .padding(.bottom, DSWrapLayout.contentBottom)
                            // 한 장은 적어도 화면 높이. 내용이 길면 더 길어진다.
                            .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .topLeading)
                            .background(page.paper)
                            .onGeometryChange(for: CGFloat.self) {
                                $0.size.height
                            } action: {
                                heights[page] = $0
                            }
                            .id(page)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(WrapPaging(heights: model.wrapPages.map { heights[$0] ?? proxy.size.height }))
            .scrollPosition(id: Binding(get: { model.currentPage }, set: { model.showPage($0) }))
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
        }
        .ignoresSafeArea()
        // 상태 표시줄 칸과 넘기는 사이 빈 곳도 지금 장의 색으로 칠한다.
        .background(current.paper.ignoresSafeArea())
        .overlay(alignment: .top) { progress }
        .overlay(alignment: .bottom) { bottom }
        .environment(\.colorScheme, .light)
        // 장을 넘길 때마다 가볍게 한 번.
        .sensoryFeedback(.selection, trigger: model.pageFeedbackCount)
        // 장 등장, 큰 숫자 세기, 마치기의 진동(시제품 `ProtoHaptics`).
        .sensoryFeedback(trigger: model.wrapHapticEvent) { _, event in event.map(Self.feedback) }
        .onChange(of: current) { grown = false }
        .task(id: current) { await enter(current) }
    }

    private static func feedback(_ event: SummaryModel.WrapHapticEvent) -> SensoryFeedback {
        switch event.haptic {
        case .tick: .selection
        case .landing(let level): DSHaptic.level(level)
        case .finish: .success
        }
    }

    /// 넘김이 멈춘 뒤 조금 기다렸다가 튕기며 자란다. 첫 장이면 큰 숫자를 0부터 센다.
    private func enter(_ page: SummaryModel.WrapPage) async {
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        DSMotion.perform(DSMotion.wrapGrow) { grown = true }
        model.pageDidSettle(page)
        if page == .time { await model.countUpMinutes() }
    }

    /// 위 진행 막대. 장마다 한 칸, 지금 장까지 찬다.
    private var progress: some View {
        HStack(spacing: DSWrapLayout.progressGap) {
            ForEach(Array(model.progressFilled.enumerated()), id: \.offset) { _, filled in
                Capsule()
                    .fill(filled ? current.ink : current.ink.opacity(DSWrapLayout.progressDim))
                    .frame(height: DSWrapLayout.progressHeight)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.top, DSWrapLayout.progressTop)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// 아래 넘김 안내와 "마치기" 캡슐. 캡슐은 지금 장의 글자색으로 채우고 글자는 장 바탕색이다.
    private var bottom: some View {
        VStack(spacing: DSWrapLayout.itemGap) {
            if !isLast {
                VStack(spacing: DSWrapLayout.hintGap) {
                    Image(systemName: "chevron.up")
                        .dsTextStyle(.wrapBarName)
                    Text(.summaryWrapHint)
                        .dsTextStyle(.note)
                }
                .foregroundStyle(current.ink.opacity(DSWrapLayout.hintOpacity))
                .dsBob(isActive: true, distance: DSWrapLayout.hintBob, animation: DSMotion.wrapHint)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .transition(DSTransition.fade)
            }
            Button {
                model.confirm()
            } label: {
                Text(SummaryModel.confirmTitle)
                    .dsTextStyle(.wrapButton)
                    .foregroundStyle(current.paper)
                    .frame(maxWidth: .infinity)
                    .frame(height: DSWrapLayout.finishHeight)
                    .background(current.ink, in: .capsule)
            }
            .dsPressable()
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.bottom, DSWrapLayout.finishBottom)
        // 늘 떠 있는 아래 칸이라 장 아래 여백(`contentBottom`)을 넘지 않게 글자 크기를 묶는다(독서 중 떠 있는 버튼과 같음).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .dsAnimation(DSMotion.wrapBar, value: current)
    }

    @ViewBuilder
    private func pageContent(_ page: SummaryModel.WrapPage) -> some View {
        switch page {
        case .time: timePage
        case .levels: levelsPage
        case .life: lifePage
        case .actions: actionsPage
        }
    }

    private func title(_ text: String) -> some View {
        Text(text)
            .dsTextStyle(.wrapTitle)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: 읽은 시간

    private var timePage: some View {
        VStack(alignment: .leading, spacing: DSWrapLayout.timeGap) {
            title(String(localized: .summaryWrapTimeTitle))
            HStack(alignment: .lastTextBaseline, spacing: DSWrapLayout.unitGap) {
                Text(model.shownMinutes, format: .number)
                    .dsTextStyle(.wrapHero)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(model.shownMinutes)))
                    .dsAnimation(DSMotion.wrapCount, value: model.shownMinutes)
                Text(.summaryWrapMinutesUnit)
                    .dsTextStyle(.wrapHeroUnit)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.readTimeText)
            Text(model.wrapLeadText)
                .opacity(DSWrapLayout.leadOpacity)
                .padding(.top, DSWrapLayout.leadTop)
        }
        .padding(.top, DSWrapLayout.timeTop)
    }

    // MARK: 울림

    private var levelsPage: some View {
        let counts = model.levelCounts
        let names = model.levelNames
        let top = max(1, counts.max() ?? 1)
        return VStack(alignment: .leading, spacing: DSWrapLayout.sectionGap) {
            title(model.levelsTitle)
            HStack(alignment: .bottom, spacing: DSWrapLayout.barGap) {
                ForEach(counts.indices, id: \.self) { index in
                    VStack(spacing: DSWrapLayout.barLabelGap) {
                        Text(counts[index], format: .number)
                            .dsTextStyle(.wrapCount)
                        RoundedRectangle(cornerRadius: DSWrapLayout.barRadius)
                            .fill(DSColor.wrapLevels[index % DSColor.wrapLevels.count])
                            .frame(height: grown ? barHeight(counts[index], top: top) : 0)
                        Text(names.indices.contains(index) ? names[index] : "")
                            .dsTextStyle(.wrapBarName)
                            .opacity(DSWrapLayout.leadOpacity)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            // 막대 다섯 칸은 가로 폭이 정해져 있어 이름이 잘리지 않게 글자 크기를 묶는다. 읽는 글은 이름 전체다.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            // 글자가 커지면 막대 칸도 같이 길어진다(장이 늘어난다).
            .frame(minHeight: DSWrapLayout.barChart, alignment: .bottom)
        }
        .padding(.top, DSWrapLayout.contentTop)
    }

    private func barHeight(_ count: Int, top: Int) -> CGFloat {
        DSWrapLayout.barMin + CGFloat(count) / CGFloat(top) * DSWrapLayout.barRange
    }

    // MARK: 인생문장

    private var lifePage: some View {
        VStack(alignment: .leading, spacing: DSWrapLayout.sectionGap) {
            title(model.lifeTitle)
            if let item = model.lifeSentence {
                VStack(alignment: .leading, spacing: DSWrapLayout.itemGap) {
                    // 사용자가 남긴 문장을 따옴표로 감싼다(시제품대로).
                    Text(verbatim: "“\(item.text)”")
                        .sentenceStyle(.wrapQuote)
                        .foregroundStyle(DSColor.wrapOnDark)
                        .fixedSize(horizontal: false, vertical: true)
                    if !model.lifeMetaParts.isEmpty {
                        // 쪽, 울림 이름, 감정을 중앙점 없이 띄어 잇는다(`ios.md` "말").
                        Text(model.lifeMetaParts.joined(separator: "  "))
                            .dsTextStyle(.note)
                            .foregroundStyle(DSColor.lifeGold)
                    }
                }
                .padding(DSWrapLayout.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DSColor.ink, in: .rect(cornerRadius: DSWrapLayout.cardRadius))
                .overlay {
                    // 울림 5(인생문장)만 금색 테(SEO-278).
                    if model.isLifeSentenceGold {
                        RoundedRectangle(cornerRadius: DSWrapLayout.cardRadius)
                            .stroke(DSColor.lifeGoldLine, lineWidth: DSWrapLayout.cardLine)
                    }
                }
                .shadow(color: DSColor.wrapShadow, radius: DSWrapLayout.cardShadowRadius, y: DSWrapLayout.cardShadowY)
                .scaleEffect(grown ? 1 : DSWrapLayout.cardStartScale)
                .opacity(grown ? 1 : 0)
            }
        }
        .padding(.top, DSWrapLayout.contentTop)
    }

    // MARK: 해보기

    private var actionsPage: some View {
        VStack(alignment: .leading, spacing: DSWrapLayout.itemGap) {
            title(String(localized: .summaryWrapActionsTitle))
            ForEach(model.actions, id: \.id) { action in
                Text(action.content)
                    .dsTextStyle(.wrapTitle)
                    .foregroundStyle(DSColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(DSWrapLayout.actionPadding)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DSColor.surface, in: .rect(cornerRadius: DSWrapLayout.actionRadius))
                    .offset(y: grown ? 0 : DSWrapLayout.actionStartOffset)
                    .opacity(grown ? 1 : 0)
            }
            Text(SummaryModel.wrapActionsNote)
                .dsTextStyle(.body)
                .opacity(DSWrapLayout.noteOpacity)
        }
        .padding(.top, DSWrapLayout.contentTop)
    }
}

/// 결산 장 넘김. 장마다 맨 위에서 멈추고(시스템 `.paging`처럼 한 번에 한 장), 화면보다 긴 장은 그 안에서 자유롭게 움직이다가
/// 장 끝에서 한 번 멈춘 뒤 더 끌면 다음 장으로 넘어간다. 장 안 내용이 잘리지 않게 한다.
private struct WrapPaging: ScrollTargetBehavior {
    /// 장 높이, 장 순서대로.
    let heights: [CGFloat]

    func updateTarget(_ target: inout ScrollTarget, context: TargetContext) {
        let screen = context.containerSize.height
        guard screen > 0, !heights.isEmpty else { return }
        var tops: [CGFloat] = []
        var y: CGFloat = 0
        for height in heights {
            tops.append(y)
            y += height
        }
        let start = context.originalTarget.rect.minY
        let proposed = target.rect.minY
        let index = tops.lastIndex { $0 <= start + 1 } ?? 0
        let low = tops[index]
        let high = low + max(0, heights[index] - screen)
        let push = screen * DSWrapLayout.pageAdvanceRatio

        if proposed > high {
            // 장 끝까지 오지 않았으면 장 끝에서 먼저 멈춘다. 장 끝에서 충분히 끌었으면 다음 장 맨 위.
            if start < high - 1 || proposed <= high + push || index + 1 >= tops.count {
                target.rect.origin.y = high
            } else {
                target.rect.origin.y = tops[index + 1]
            }
        } else if proposed < low {
            // 장 맨 위가 아니었으면 맨 위에서 멈춘다. 맨 위에서 충분히 끌었으면 앞 장의 끝.
            if start > low + 1 || proposed >= low - push || index == 0 {
                target.rect.origin.y = low
            } else {
                target.rect.origin.y = tops[index - 1] + max(0, heights[index - 1] - screen)
            }
        }
    }
}
