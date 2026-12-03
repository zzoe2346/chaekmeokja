import DesignSystem
import SwiftUI

/// 독서 완료 요약(S11, `v2-Summary`). 닫기 버튼은 없고 "마치기"가 나가는 길이다.
/// 요약을 받으면 위로 한 장씩 넘기는 결산 장(SEO-278)을 그린다.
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
                SummaryWrap(model: model) { confirmButton }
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

    private var confirmButton: some View {
        Button(SummaryModel.confirmTitle) { model.confirm() }
            .dsPrimary(fullWidth: true)
    }
}

// MARK: - 결산 장

/// 장마다 바탕과 글자 색 모드. 바탕은 화면 모드와 상관없이 같은 색이다(밝은 모드 값으로 고정).
/// 이 흐름에서만 색·검은 바탕을 쓴다(`ios.md` "세션 네 단계").
extension SummaryModel.WrapPage {
    fileprivate var paper: Color {
        switch self {
        case .time: DSColor.brand
        case .levels: DSColor.ink
        case .life: DSColor.night
        case .actions: DSColor.lifeGold
        }
    }

    /// 바탕 위 글자와 부품의 색 모드. 짙은 바탕은 어두운 모드 토큰, 금색 바탕은 밝은 모드 토큰.
    fileprivate var scheme: ColorScheme {
        self == .actions ? .light : .dark
    }
}

/// 위로 한 장씩 넘기는 결산(SEO-278). 위에 진행 막대, 아래에 "마치기"가 늘 있다.
/// 장 바탕은 상태 표시줄 칸까지 덮는다.
private struct SummaryWrap<Confirm: View>: View {
    let model: SummaryModel
    @ViewBuilder let confirm: () -> Confirm

    /// 한 번 보인 장. 처음 보일 때 막대가 자라고 카드가 떠오른다.
    @State private var shown: Set<SummaryModel.WrapPage> = []

    private var current: SummaryModel.WrapPage { model.currentPage ?? .time }
    private var isLast: Bool { model.wrapPages.last == current }

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.vertical) {
                LazyVStack(spacing: 0) {
                    ForEach(model.wrapPages, id: \.self) { page in
                        pageContent(page)
                            .padding(.horizontal, DSSpacing.s6)
                            // 진행 막대 아래부터, "마치기" 위까지.
                            .padding(.top, proxy.safeAreaInsets.top + DSSpacing.s8)
                            .padding(.bottom, proxy.safeAreaInsets.bottom + DSSpacing.s4)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                            .environment(\.colorScheme, page.scheme)
                            .background { page.paper.environment(\.colorScheme, .light) }
                            .containerRelativeFrame([.horizontal, .vertical])
                            .id(page)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: Binding(get: { model.currentPage }, set: { model.showPage($0) }))
            .scrollIndicators(.hidden)
            .ignoresSafeArea()
        }
        // 상태 표시줄 칸과 넘기는 사이 빈 곳도 지금 장의 색으로 칠한다.
        .background { current.paper.environment(\.colorScheme, .light).ignoresSafeArea() }
        .overlay(alignment: .top) { progress }
        .dsBottomBar(animating: isLast) {
            if !isLast {
                VStack(spacing: DSSpacing.s1) {
                    Image(systemName: "chevron.up")
                    Text(.summaryWrapHint)
                }
                .dsTextStyle(.meta)
                .foregroundStyle(DSColor.inkSecondary)
                .dsNudge(isActive: true, distance: DSSpacing.s1)
                .accessibilityHidden(true)
                .transition(DSTransition.fade)
            }
            confirm()
        }
        .environment(\.colorScheme, current.scheme)
        .dsAnimation(value: current)
        // 장을 넘길 때마다 한 번.
        .sensoryFeedback(.selection, trigger: model.pageFeedbackCount)
        .task(id: current) { await enter(current) }
    }

    /// 위 진행 막대. 장마다 한 칸, 지금 장까지 찬다.
    private var progress: some View {
        HStack(spacing: DSSpacing.s1) {
            ForEach(Array(model.progressFilled.enumerated()), id: \.offset) { _, filled in
                Capsule()
                    .fill(filled ? DSColor.ink : DSColor.inkTertiary)
                    .frame(height: 3)
            }
        }
        .padding(.horizontal, DSSpacing.s6)
        .padding(.top, DSSpacing.s2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func enter(_ page: SummaryModel.WrapPage) async {
        // 넘김이 멈춘 뒤 자라게 조금 기다린다.
        try? await Task.sleep(for: .milliseconds(150))
        guard !Task.isCancelled else { return }
        shown.insert(page)
        if page == .time { await model.countUpMinutes() }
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

    // MARK: 읽은 시간

    private var timePage: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            if let title = model.bookTitle, let paletteIndex = model.bookPaletteIndex {
                // 책 칩은 그 책 색 면(SEO-232).
                StatusChip(title, tone: .onBook)
                    .lineLimit(1)
                    .background(BookCoverPalette.color(at: paletteIndex), in: .capsule)
            }
            DSSectionHeader(String(localized: .summaryWrapTimeTitle))
            HStack(alignment: .lastTextBaseline, spacing: DSSpacing.s1) {
                Text(model.shownMinutes, format: .number)
                    .dsTextStyle(.timer)
                    .contentTransition(.numericText(value: Double(model.shownMinutes)))
                    .dsAnimation(DSMotion.press, value: model.shownMinutes)
                Text(.summaryWrapMinutesUnit)
                    .dsTextStyle(.screenTitle)
            }
            .foregroundStyle(DSColor.ink)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(model.readTimeText)
            // 숫자 칸 둘: 찍은 사진, 남긴 문장(SEO-232). 칸 사이 줄과 큰 글자의 세로 쌓기는 `StatLine`이 맡는다.
            StatLine(cells: {
                ForEach(model.wrapStats, id: \.label) { item in
                    StatLine.Cell(item)
                }
            })
            // 장 높이를 채우지 않게 내용 높이만.
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, DSSpacing.s4)
            .background(DSColor.onBookFill, in: .rect(cornerRadius: DSRadius.lg))
            .padding(.top, DSSpacing.s4)
        }
    }

    // MARK: 울림

    private var levelsPage: some View {
        let counts = model.levelCounts
        let names = model.levelNames
        let top = max(1, counts.max() ?? 1)
        let grown = shown.contains(.levels)
        return VStack(alignment: .leading, spacing: DSSpacing.s6) {
            DSSectionHeader(model.levelsTitle)
            HStack(alignment: .bottom, spacing: DSSpacing.s3) {
                ForEach(counts.indices, id: \.self) { index in
                    VStack(spacing: DSSpacing.s2) {
                        Text(counts[index], format: .number)
                            .dsTextStyle(.itemTitle)
                            .foregroundStyle(DSColor.ink)
                        RoundedRectangle(cornerRadius: DSRadius.md)
                            .fill(index == counts.count - 1 ? DSColor.lifeGold : DSColor.brand)
                            .frame(height: grown ? barMin + CGFloat(counts[index]) / CGFloat(top) * barRange : 0)
                        Text(names.indices.contains(index) ? names[index] : "")
                            .dsTextStyle(.meta)
                            .foregroundStyle(DSColor.inkSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(height: barMin + barRange + barLabels, alignment: .bottom)
            .dsAnimation(DSMotion.gentle, value: grown)
        }
    }

    /// 0개 막대도 보이는 높이.
    private var barMin: CGFloat { 24 }
    /// 가장 많은 막대가 더 자라는 높이.
    private var barRange: CGFloat { 200 }
    /// 막대 위 숫자와 아래 이름 자리.
    private var barLabels: CGFloat { 64 }

    // MARK: 인생문장

    private var lifePage: some View {
        let grown = shown.contains(.life)
        return VStack(alignment: .leading, spacing: DSSpacing.s6) {
            DSSectionHeader(model.lifeTitle)
            if let item = model.lifeSentence {
                VStack(alignment: .leading, spacing: DSSpacing.s3) {
                    Text(item.text)
                        .sentenceStyle(.quoteHero)
                        .foregroundStyle(DSColor.ink)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: DSSpacing.s2) {
                        if let page = model.pageText(item) { Text(page) }
                        if let level = model.lifeLevelName { Text(level) }
                    }
                    .dsTextStyle(.meta)
                    .foregroundStyle(model.isLifeSentenceGold ? DSColor.lifeGold : DSColor.inkSecondary)
                }
                .padding(DSSpacing.s6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.xl))
                .overlay {
                    // 울림 5(인생문장)만 금색 테두리(SEO-274 토큰).
                    if model.isLifeSentenceGold {
                        RoundedRectangle(cornerRadius: DSRadius.xl)
                            .strokeBorder(DSColor.lifeGoldLine, lineWidth: DSStroke.regular * 2)
                    }
                }
                .scaleEffect(grown ? 1 : 0.9)
                .opacity(grown ? 1 : 0)
                .dsAnimation(DSMotion.gentle, value: grown)
            }
        }
    }

    // MARK: 해보기

    private var actionsPage: some View {
        let grown = shown.contains(.actions)
        return VStack(alignment: .leading, spacing: DSSpacing.s3) {
            DSSectionHeader(String(localized: .summaryWrapActionsTitle))
            ForEach(model.actions, id: \.id) { action in
                Text(action.content)
                    .dsTextStyle(.itemTitle)
                    .foregroundStyle(DSColor.ink)
                    .padding(DSSpacing.s4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
                    .dsCardShadow()
            }
            .offset(y: grown ? 0 : DSSpacing.s8)
            .opacity(grown ? 1 : 0)
            .dsAnimation(DSMotion.gentle, value: grown)
            Text(SummaryModel.actionsFootnote)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.inkSecondary)
        }
    }
}
