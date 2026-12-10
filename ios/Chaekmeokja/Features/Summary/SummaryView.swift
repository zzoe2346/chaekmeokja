import DesignSystem
import SwiftUI

/// 독서 완료 요약(S11, `v2-Summary`). 닫기 버튼은 없고 "마치기"가 나가는 길이다.
/// 요약을 받으면 한 장 결산(캔버스 시안 DA1)을 그린다. 검은 머리의 큰 숫자, 그 위에 걸친 초록 인생문장 카드, 울림 막대, 남긴 문장 목록.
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

    /// 불러오지 못했을 때의 "마치기".
    private var confirmButton: some View {
        Button(model.confirmButtonTitle) { model.confirm() }
            .dsPrimary(fullWidth: true)
    }
}

// MARK: - 한 장 결산

/// 한 장 결산(캔버스 시안 DA1). 스크롤 없이 한눈에 보이게 짠다. 글자를 크게 키워 넘치면 그때만 스크롤된다.
/// 결산은 화면 모드와 상관없이 밝은 모드 값으로 그린다(검은 머리와 초록 카드가 시안과 같은 색).
private struct SummaryWrap: View {
    let model: SummaryModel

    /// 막대가 자라고 인생문장 카드가 떠올랐는지.
    @State private var grown = false
    #if DEBUG
        /// `-screen summary -state share…`: 결산이 뜨면 그 시안으로 공유 시트를 열고, `shareS1` 등은 영상까지 만든다.
        @Environment(\.screenOpensShare) private var screenOpensShare
        @Environment(\.screenMakesShare) private var screenMakesShare
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: DSWrapLayout.cardGap) {
                hero
                VStack(spacing: DSWrapLayout.cardGap) {
                    // 문장은 결산이 뜬 뒤에 와서, 카드와 공유 버튼은 떠오르며 나타난다.
                    if model.wrapPages.contains(.life) { lifeCard.transition(DSTransition.rise) }
                    if model.wrapPages.contains(.levels) { levelsCard.transition(DSTransition.rise) }
                    if model.wrapPages.contains(.sentences) { sentencesCard.transition(DSTransition.rise) }
                    if model.canShare { shareButton.transition(DSTransition.rise) }
                }
                .padding(.horizontal, DSSpacing.s4)
                .padding(.top, model.wrapPages.contains(.life) ? -DSWrapLayout.cardOverlap - DSWrapLayout.cardGap : 0)
            }
            .padding(.bottom, DSSpacing.s4)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollIndicators(.hidden)
        .dsBottomBar {
            Button(model.confirmButtonTitle) { model.confirm() }
                .dsPrimary(fullWidth: true)
        }
        // 상태 표시줄 칸은 검은 머리와 같은 색, 그 아래는 바탕색.
        .background {
            GeometryReader { proxy in
                VStack(spacing: 0) {
                    DSColor.ink.frame(height: proxy.safeAreaInsets.top)
                    DSColor.bg
                }
                .ignoresSafeArea()
            }
        }
        .environment(\.colorScheme, .light)
        // 큰 숫자 세기와 마치기의 진동(시제품 `ProtoHaptics`).
        .sensoryFeedback(trigger: model.wrapHapticEvent) { _, event in event.map(Self.feedback) }
        .task { await enter() }
        // 결산 공유 시트(시안과 문장 고르기, 영상 만들기, iOS 공유 시트).
        .finishShareSheet(model: model.share) { model.closeShare() }
        #if DEBUG
            .task(id: model.canShare) {
                guard let style = screenOpensShare, model.canShare else { return }
                model.openShare(style: style)
                if screenMakesShare { await model.share?.share(presents: false) }
            }
        #endif
    }

    /// "공유하기". 결산을 짧은 영상으로 만들어 보낸다.
    private var shareButton: some View {
        Button {
            model.openShare()
        } label: {
            Label(String(localized: .finishShareShare), systemImage: "square.and.arrow.up")
        }
        .dsCapsule()
        .padding(.top, DSSpacing.s2)
    }

    private static func feedback(_ event: SummaryModel.WrapHapticEvent) -> SensoryFeedback {
        switch event.haptic {
        case .tick: .selection
        case .landing(let level): DSHaptic.level(level)
        case .finish: .success
        }
    }

    /// 뜨고 조금 기다렸다가 막대가 자라고 카드가 떠오른다. 큰 숫자는 0부터 센다.
    private func enter() async {
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        DSMotion.perform(DSMotion.wrapGrow) { grown = true }
        await model.countUpMinutes()
    }

    // MARK: 검은 머리

    private var hero: some View {
        VStack(alignment: .leading, spacing: DSWrapLayout.heroGap) {
            HStack {
                if let title = model.bookTitle {
                    Text(title)
                        .lineLimit(1)
                }
                Spacer(minLength: DSSpacing.s2)
                if let date = model.sessionDate {
                    Text(date, format: .dateTime.month().day())
                }
            }
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.wrapOnDark.opacity(DSWrapLayout.dimOpacity))
            if !model.hidesReadTime { heroMinutes }
            Text(model.wrapLeadText)
                .dsTextStyle(.wrapTitle)
                .accessibilityAddTraits(.isHeader)
        }
        .foregroundStyle(DSColor.wrapOnDark)
        .padding(.horizontal, DSSpacing.s5)
        .padding(.top, DSWrapLayout.heroTop)
        .padding(.bottom, model.wrapPages.contains(.life) ? DSWrapLayout.heroBottom : DSSpacing.s6)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 바탕색 칠은 상태 표시줄 칸까지 덮는다.
        .background(DSColor.ink)
    }

    /// 머리의 큰 분 숫자와 "분 읽고". 스캔 세션은 그리지 않는다.
    private var heroMinutes: some View {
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
    }

    // MARK: 인생문장

    @ViewBuilder
    private var lifeCard: some View {
        if let item = model.lifeSentence {
            VStack(alignment: .leading, spacing: DSWrapLayout.lifeGap) {
                HStack(spacing: DSSpacing.s1) {
                    if let rating = model.lifeSentenceRating {
                        stars(rating)
                    }
                    Text(model.lifeTitle)
                        .dsTextStyle(.note)
                        .accessibilityAddTraits(.isHeader)
                }
                .foregroundStyle(DSColor.onBrand.opacity(DSWrapLayout.dimOpacity))
                // 사용자가 남긴 문장을 따옴표로 감싼다(시제품대로).
                Text(verbatim: "“\(item.text)”")
                    .sentenceStyle(.quoteHero)
                    .lineLimit(DSWrapLayout.quoteLines)
                    .fixedSize(horizontal: false, vertical: true)
                if let page = model.pageText(item) {
                    Text(page)
                        .dsTextStyle(.meta)
                        .foregroundStyle(DSColor.onBrand.opacity(DSWrapLayout.dimOpacity))
                }
            }
            .foregroundStyle(DSColor.onBrand)
            .padding(DSWrapLayout.lifePadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DSColor.brand, in: .rect(cornerRadius: DSWrapLayout.lifeRadius))
            .shadow(
                color: DSColor.ink.opacity(DSWrapLayout.lifeShadowOpacity), radius: DSWrapLayout.lifeShadowRadius,
                y: DSWrapLayout.lifeShadowY
            )
            .scaleEffect(grown ? 1 : DSWrapLayout.cardStartScale)
            .opacity(grown ? 1 : 0)
        }
    }

    // MARK: 울림

    private var levelsCard: some View {
        let counts = model.levelCounts
        let names = model.levelNames
        let top = max(1, counts.max() ?? 1)
        return VStack(alignment: .leading, spacing: DSWrapLayout.levelGap) {
            cardTitle(model.levelsTitle)
            ForEach(counts.indices, id: \.self) { index in
                let name = names.indices.contains(index) ? names[index] : ""
                HStack(spacing: DSSpacing.s2) {
                    stars(index + 1)
                        .foregroundStyle(DSColor.brand)
                        .frame(width: DSWrapLayout.starsWidth, alignment: .leading)
                    Text(name)
                        .dsTextStyle(.meta)
                        .foregroundStyle(DSColor.inkSecondary)
                        .lineLimit(1)
                        .frame(width: DSWrapLayout.levelNameWidth, alignment: .leading)
                    bar(fraction: CGFloat(counts[index]) / CGFloat(top))
                    Text(counts[index], format: .number)
                        .dsTextStyle(.meta)
                        .bold()
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(name) \(String(localized: .summaryWrapCount(counts[index])))")
            }
            // 별·이름 칸 폭이 정해져 있어 글자 크기를 묶는다.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
        .padding(DSWrapLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSWrapLayout.cardRadius))
    }

    private func bar(fraction: CGFloat) -> some View {
        Capsule()
            .fill(DSColor.surfaceSunken)
            .frame(height: DSWrapLayout.barHeight)
            .overlay(alignment: .leading) {
                GeometryReader { proxy in
                    Capsule()
                        .fill(DSColor.brand)
                        .frame(width: grown ? proxy.size.width * fraction : 0)
                }
            }
            .clipShape(.capsule)
    }

    // MARK: 남긴 문장

    private var sentencesCard: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                cardTitle(String(localized: .summaryWrapSentencesTitle))
                Spacer(minLength: DSSpacing.s2)
                Text(model.wrapSentenceCountText)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkTertiary)
            }
            .padding(.bottom, DSSpacing.s1)
            ForEach(Array(model.wrapSentences.enumerated()), id: \.element.id) { index, item in
                if index > 0 { Divider().overlay(DSColor.separator) }
                VStack(alignment: .leading, spacing: DSSpacing.s1) {
                    Text(item.text)
                        .sentenceStyle(.sentenceMuted)
                        .foregroundStyle(DSColor.ink)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: DSSpacing.s2) {
                        if let rating = model.rating(item) {
                            stars(rating)
                                .foregroundStyle(DSColor.brand)
                        }
                        if let page = model.pageText(item) {
                            Text(page)
                                .dsTextStyle(.meta)
                                .foregroundStyle(DSColor.inkTertiary)
                        }
                    }
                }
                .padding(.vertical, DSWrapLayout.sentenceRowPadding)
            }
        }
        .padding(DSWrapLayout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: .rect(cornerRadius: DSWrapLayout.cardRadius))
    }

    // MARK: 공통

    private func cardTitle(_ text: String) -> some View {
        DSSectionHeader(text)
    }

    /// 채운 별 `count`개.
    private func stars(_ count: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<max(0, min(count, 5)), id: \.self) { _ in
                Image(systemName: "star.fill")
            }
        }
        .dsTextStyle(.wrapBarName)
        .imageScale(.small)
        .accessibilityHidden(true)
    }
}
