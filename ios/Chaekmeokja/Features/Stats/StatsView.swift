import APIClient
import DesignSystem
import SwiftUI

/// 기록 탭. 한 달 동안 읽은 날, 읽은 시간, 남긴 문장을 모아 본다.
/// 모양은 Claude Design 캔버스 "인생문장 통계 탭 시안"의 추천 조합: 검은 머리(큰 문장 수와 쌓인 선),
/// 읽은 날 고리, 달력, 울림, 언제 읽었나(주마다와 시간대), 어느 책에서 남겼나.
struct StatsView: View {
    @Environment(AppModel.self) private var appModel
    @State private var model: StatsModel?

    var body: some View {
        // 모델을 만들기 전에도 같은 윗줄과 바탕에 불러오는 중을 그린다. 모델이 생기는 것은 단계가 바뀌는 것이 아니라
        // 흐려지지 않고, 불러오는 중 → 내용(또는 실패) 한 번만 흐려진다.
        StatsContent(model: model)
            .dsPhaseTransition(model?.phase ?? .loading)
            .task {
                let model = self.model ?? appModel.makeStatsModel()
                self.model = model
                await model.load()
            }
    }
}

private struct StatsContent: View {
    let model: StatsModel?

    var body: some View {
        Group {
            if let model {
                switch model.phase {
                case .failed, .notFound:
                    LoadFailedState(title: String(localized: .statsLoadFailed)) { Task { await model.retry() } }
                case .loading:
                    DSLoadingState()
                case .loaded:
                    loaded(model)
                }
            } else {
                DSLoadingState()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DSColor.bg)
        // 윗줄(기록, 달 옮기기)은 다른 탭의 큰 제목처럼 제자리에 있고, 큰 숫자와 선만 그 아래로 스크롤된다.
        .safeAreaInset(edge: .top, spacing: 0) { StatsTopBar(model: model) }
    }

    private func loaded(_ model: StatsModel) -> some View {
        ScrollView {
            VStack(spacing: 0) {
                StatsHeader(model: model)
                cards(model)
                    .padding(.horizontal, DSSpacing.s4)
                    .padding(.top, DSSpacing.s4)
                    .padding(.bottom, DSSpacing.s8)
                    .opacity(model.isSwitching ? 0.5 : 1)
            }
            // 다시 받은 기록과 달 옮기기 반투명은 모델이 `DSMotion.perform`으로 바꾼다.
        }
    }

    private func cards(_ model: StatsModel) -> some View {
        VStack(spacing: DSSpacing.s4) {
            if model.isEmpty {
                StatsCardBox {
                    DSEmptyState(
                        title: String(localized: .statsEmptyTitle), detail: String(localized: .statsEmptyBody),
                        systemImage: "book.closed")
                }
            } else {
                StatsRingHero(model: model)
                StatsCalendar(model: model)
                if model.hasFeelings { StatsFeelings(model: model) }
                if (model.stats?.readSeconds ?? 0) > 0 { StatsTimeCard(model: model) }
                if !(model.stats?.books.isEmpty ?? true) { StatsBooks(model: model) }
            }
        }
    }
}

// MARK: - 머리

/// 한 장 결산처럼 검은 면에 큰 숫자, 그 아래 한 달 동안 쌓인 문장 선. 밝은 모드 값으로 고정한다.
private struct StatsHeader: View {
    let model: StatsModel

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                Text(verbatim: "\(model.stats?.sentenceCount ?? 0)").dsTextStyle(.wrapHero)
                    .contentTransition(.numericText(value: Double(model.stats?.sentenceCount ?? 0)))
                Text(.statsHeaderSentences).dsTextStyle(.wrapTitle)
            }
            Text(model.summaryText)
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.wrapOnDark.opacity(0.75))
            StatsCumulativeChart(points: model.cumulativeSentences)
                .frame(height: 84)
                .padding(.top, DSSpacing.s2)
            HStack {
                Text(.statsChartDay(1))
                Spacer()
                Text(.statsChartDay(model.stats?.daysInMonth ?? 30))
            }
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.wrapOnDark.opacity(0.6))
            .accessibilityHidden(true)
        }
        .foregroundStyle(DSColor.wrapOnDark)
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s2)
        .padding(.bottom, DSSpacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 검은 면을 위로 길게 깔아 상태 표시줄 밑과 당겨 내렸을 때도 검게 보이게 한다. 머리와 함께 스크롤된다.
        .background { DSColor.ink.padding(.top, StatsLayout.headerBleedTop) }
        .environment(\.colorScheme, .light)
    }
}

/// 고정 윗줄. 다른 탭 큰 제목과 같은 높이(44)에 "기록"과 달 옮기기를 둔다. 검은 면은 상태 표시줄까지 덮는다.
private struct StatsTopBar: View {
    let model: StatsModel?

    var body: some View {
        HStack {
            Text(.statsTitle).dsTextStyle(.tabTitle).accessibilityAddTraits(.isHeader)
            Spacer()
            if let model, model.phase == .loaded {
                StatsMonthSwitcher(model: model)
            }
        }
        .foregroundStyle(DSColor.wrapOnDark)
        .padding(.horizontal, DSSpacing.s4)
        .frame(height: DSSpacing.tapMin)
        .background { DSColor.ink.ignoresSafeArea(edges: .top) }
        .environment(\.colorScheme, .light)
    }
}

private struct StatsMonthSwitcher: View {
    let model: StatsModel

    var body: some View {
        HStack(spacing: DSSpacing.s1) {
            arrow("chevron.left", label: String(localized: .statsPreviousMonth), enabled: model.canShowPrevious) {
                await model.showPrevious()
            }
            Text(model.monthTitle).dsTextStyle(.itemTitle).monospacedDigit()
                .contentTransition(.numericText())
            arrow("chevron.right", label: String(localized: .statsNextMonth), enabled: model.canShowNext) {
                await model.showNext()
            }
        }
        .foregroundStyle(DSColor.wrapOnDark)
        .padding(.horizontal, DSSpacing.s1)
        // 누를 수 있는 한 덩어리로 보이게 옅은 면에 올린다. 검은 단색 위라 유리는 쓰지 않는다.
        .background(DSColor.wrapOnDark.opacity(0.14), in: .capsule)
        // 윗줄 높이가 정해져 있어 가장 큰 글자에서 더 커지지 않는다. 커지면 달 이름이 잘린다.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func arrow(
        _ symbol: String, label: String, enabled: Bool, action: @escaping @MainActor () async -> Void
    ) -> some View {
        Button {
            Task { await action() }
        } label: {
            Image(systemName: symbol)
                .frame(width: 36, height: 36)
                .minTapTarget(width: 36, height: 36)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 0.85 : 0.25)
        .accessibilityLabel(label)
    }
}

private struct StatsCumulativeChart: View {
    let points: [Double]
    /// 처음 보일 때 왼쪽에서 오른쪽으로 그려 나간다.
    @State private var grown = false

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let step = points.count > 1 ? w / Double(points.count - 1) : 0
            let pts = points.enumerated().map { index, value in
                CGPoint(x: step * Double(index), y: h - value * (h - 8) - 2)
            }
            if let first = pts.first, let last = pts.last {
                let line = Path { path in
                    path.move(to: first)
                    path.addLines(pts)
                }
                ZStack {
                    Path { path in
                        path.addPath(line)
                        path.addLine(to: CGPoint(x: last.x, y: h))
                        path.addLine(to: CGPoint(x: 0, y: h))
                        path.closeSubpath()
                    }
                    .fill(DSColor.brandTintStrong.opacity(0.22))
                    line.stroke(
                        DSColor.brandTintStrong, style: StrokeStyle(lineWidth: StatsLayout.chartLine, lineJoin: .round))
                    Circle().fill(DSColor.brandTintStrong).frame(width: 8, height: 8)
                        .position(x: last.x - 4, y: last.y)
                }
                // 달을 옮기면 선 모양은 보간되지 않으니 새 선으로 흐려지며 바꾼다.
                .id(points)
                .transition(DSTransition.fade)
                .mask(alignment: .leading) {
                    Rectangle().frame(width: grown ? w : 0)
                }
            }
        }
        .onAppear { DSMotion.perform(DSMotion.gentle) { grown = true } }
        .accessibilityHidden(true)
    }
}

// MARK: - 카드

private struct StatsCardBox<Content: View>: View {
    var title: String?
    var note: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            if let title {
                HStack(alignment: .firstTextBaseline) {
                    DSCardTitle(title)
                    Spacer()
                    if let note { Text(note).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary) }
                }
            }
            content
        }
        .padding(DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 그림자는 카드 면에만 준다. 카드 전체에 주면 달력 칸과 글자마다 그림자를 따로 그려 스크롤이 무거워진다.
        .background {
            RoundedRectangle(cornerRadius: DSRadius.lg).fill(DSColor.surface).dsCardShadow()
        }
    }
}

private struct StatsRing: View {
    let progress: Double
    let color: Color
    let track: Color
    var lineWidth: CGFloat = 14
    /// 처음 보일 때 0에서 채운다.
    @State private var grown = false

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: grown ? progress : 0)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .onAppear { DSMotion.perform(DSMotion.gentle) { grown = true } }
    }
}

/// 읽은 날 고리와 읽은 시간, 독서 횟수, 가장 긴 연속.
private struct StatsRingHero: View {
    let model: StatsModel

    var body: some View {
        let stats = model.stats
        HStack(spacing: DSSpacing.s5) {
            ZStack {
                StatsRing(progress: model.readDaysFraction, color: DSColor.brand, track: DSColor.surface.opacity(0.7))
                VStack(spacing: 0) {
                    Text(verbatim: "\(stats?.readDays ?? 0)").dsTextStyle(.number)
                        .contentTransition(.numericText(value: Double(stats?.readDays ?? 0)))
                    Text(.statsRingDays(stats?.daysInMonth ?? 0)).dsTextStyle(.meta)
                        .foregroundStyle(DSColor.inkSecondary)
                }
            }
            .frame(width: 128, height: 128)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                String(localized: .statsRingAccessibility(stats?.readDays ?? 0, stats?.daysInMonth ?? 0)))
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                StatsFigure(symbol: "clock", label: String(localized: .statsFigureReadTime), value: model.readTimeText)
                StatsFigure(
                    symbol: "book", label: String(localized: .statsFigureSessions),
                    value: String(localized: .statsFigureSessionsValue(stats?.sessionCount ?? 0)))
                StatsFigure(
                    symbol: "flame.fill", label: String(localized: .statsFigureStreak),
                    value: String(localized: .statsFigureStreakValue(stats?.longestStreak ?? 0)))
            }
        }
        .padding(DSSpacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(DSColor.ink)
        .background(DSColor.brandTintStrong, in: RoundedRectangle(cornerRadius: DSRadius.xl))
    }
}

private struct StatsFigure: View {
    let symbol: String
    let label: String
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
            Image(systemName: symbol)
                .foregroundStyle(DSColor.brand)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: StatsLayout.tight) {
                Text(label).dsTextStyle(.meta).foregroundStyle(DSColor.inkSecondary)
                Text(value).dsTextStyle(.itemTitle)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StatsBar: View {
    let fraction: Double
    var height: CGFloat = 8
    var color: Color = DSColor.brand
    /// 처음 보일 때 0에서 늘인다.
    @State private var grown = false

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DSColor.surfaceSunken)
                Capsule().fill(color).frame(width: geo.size.width * (grown ? fraction : 0))
            }
        }
        .frame(height: height)
        .onAppear { DSMotion.perform(DSMotion.gentle) { grown = true } }
    }
}

/// 언제 읽었나. 주마다와 시간대를 한 카드에서 바꿔 본다.
private struct StatsTimeCard: View {
    let model: StatsModel
    @State private var byWeek = true

    var body: some View {
        let columns = byWeek ? model.weeklyColumns : model.timeOfDayColumns
        StatsCardBox(title: String(localized: .statsTimeTitle), note: StatsModel.topNote(columns)) {
            HStack(spacing: StatsLayout.tight) {
                toggle(String(localized: .statsTimeByWeek), isOn: byWeek) { byWeek = true }
                toggle(String(localized: .statsTimeByPart), isOn: !byWeek) { byWeek = false }
            }
            .padding(StatsLayout.segmentInset)
            .background(DSColor.surfaceSunken, in: Capsule())
            StatsColumnBars(columns: columns)
        }
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            DSMotion.perform(DSMotion.press, action)
        } label: {
            Text(title)
                .dsTextStyle(.sectionTitle)
                .padding(.horizontal, DSSpacing.s3)
                .frame(minHeight: DSSize.capsuleHeight)
                .foregroundStyle(isOn ? DSColor.ink : DSColor.inkSecondary)
                .background(isOn ? DSColor.surface : .clear, in: Capsule())
                .minTapTarget(height: DSSize.capsuleHeight)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 세로 막대. 가장 큰 막대만 진한 초록.
private struct StatsColumnBars: View {
    let columns: [StatsModel.Column]
    /// 처음 보일 때 바닥에서 키운다.
    @State private var grown = false

    var body: some View {
        let top = max(columns.map(\.seconds).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: StatsLayout.columnGap) {
            ForEach(columns) { column in
                let isTop = column.seconds == top
                VStack(spacing: DSSpacing.s1) {
                    Text(StatsModel.clockText(seconds: column.seconds))
                        .dsTextStyle(isTop ? .wrapBarName : .meta)
                        .foregroundStyle(isTop ? DSColor.brand : DSColor.inkTertiary)
                    UnevenRoundedRectangle(topLeadingRadius: DSRadius.sm, topTrailingRadius: DSRadius.sm)
                        .fill(isTop ? DSColor.brand : DSColor.brandTintStrong)
                        .frame(height: grown ? max(2, 96 * Double(column.seconds) / Double(top)) : 2)
                    Text(column.label).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .onAppear { DSMotion.perform(DSMotion.gentle) { grown = true } }
    }
}

/// 읽은 날 달력. 칸 색은 그달 가장 오래 읽은 날에 견준 길이.
private struct StatsCalendar: View {
    let model: StatsModel
    private let columns = Array(repeating: GridItem(.flexible(), spacing: StatsLayout.dayGap), count: 7)

    var body: some View {
        StatsCardBox(
            title: String(localized: .statsCalendarTitle(model.stats?.readDays ?? 0)),
            note: String(localized: .statsCalendarStreak(model.stats?.longestStreak ?? 0))
        ) {
            LazyVGrid(columns: columns, spacing: StatsLayout.dayGap) {
                // 요일, 빈칸, 날짜를 한 목록으로 그린다. ForEach를 나누면 id가 겹친 칸(1~6일)이 빠진다.
                ForEach(cells) { cell in
                    switch cell.kind {
                    case .weekday(let symbol):
                        Text(symbol).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                    case .blank:
                        Color.clear.frame(height: 30)
                    case .day(let day):
                        Text(verbatim: "\(day.day)")
                            .dsTextStyle(day.level > 0 ? .wrapBarName : .meta)
                            .foregroundStyle(
                                day.level == 3 ? DSColor.onBrand : (day.level == 0 ? DSColor.inkTertiary : DSColor.ink)
                            )
                            .frame(maxWidth: .infinity, minHeight: 30)
                            .background(fill(day.level), in: RoundedRectangle(cornerRadius: DSRadius.sm))
                    }
                }
            }
            .accessibilityHidden(true)
            HStack(spacing: DSSpacing.s1) {
                Spacer()
                Text(.statsCalendarShort)
                ForEach(1...3, id: \.self) { level in
                    RoundedRectangle(cornerRadius: StatsLayout.swatchRadius).fill(fill(level)).frame(
                        width: 12, height: 12)
                }
                Text(.statsCalendarLong)
            }
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.inkTertiary)
            .accessibilityHidden(true)
        }
    }

    private struct Cell: Identifiable {
        enum Kind {
            case weekday(String)
            case blank
            case day(StatsModel.CalendarDay)
        }

        let id: String
        let kind: Kind
    }

    private var cells: [Cell] {
        let weekdays = Calendar.current.veryShortStandaloneWeekdaySymbols.enumerated().map {
            Cell(id: "w\($0.offset)", kind: .weekday($0.element))
        }
        let blanks = (0..<model.firstWeekdayOffset).map { Cell(id: "b\($0)", kind: .blank) }
        let days = model.calendarDays.map { Cell(id: "d\($0.day)", kind: .day($0)) }
        return weekdays + blanks + days
    }

    private func fill(_ level: Int) -> Color {
        switch level {
        case 1: DSColor.brandTintStrong
        case 2: DSColor.brand.opacity(0.55)
        case 3: DSColor.brand
        default: DSColor.bg
        }
    }
}

/// 남긴 문장의 울림. 단계마다 별과 이름, 문장 수 막대.
private struct StatsFeelings: View {
    let model: StatsModel

    var body: some View {
        let rows = model.feelingRows
        let top = max(rows.map(\.count).max() ?? 0, 1)
        StatsCardBox(title: String(localized: .statsFeelingsTitle), note: model.topFeelingNote) {
            VStack(spacing: DSSpacing.s2) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: DSSpacing.s2) {
                        HStack(spacing: 0) {
                            ForEach(0...index, id: \.self) { _ in
                                Image(systemName: "star.fill").imageScale(.small)
                            }
                        }
                        .dsTextStyle(.meta)
                        .foregroundStyle(DSColor.brand)
                        .fixedSize()
                        .frame(width: 76, alignment: .leading)
                        .accessibilityHidden(true)
                        Text(row.name).dsTextStyle(.meta).foregroundStyle(DSColor.inkSecondary)
                            .lineLimit(1)
                            .frame(width: 56, alignment: .leading)
                        StatsBar(
                            fraction: Double(row.count) / Double(top), height: 14,
                            color: row.count == top ? DSColor.brand : DSColor.brand.opacity(0.55))
                        Text(verbatim: "\(row.count)").dsTextStyle(.wrapBarName).foregroundStyle(DSColor.ink)
                            .frame(width: 24, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// 어느 책에서 남겼나. 책 색 띠와 책별 문장 수.
private struct StatsBooks: View {
    let model: StatsModel

    var body: some View {
        let books = model.stats?.books ?? []
        let total = max(books.reduce(0) { $0 + $1.sentences }, 1)
        StatsCardBox(
            title: String(localized: .statsBooksTitle), note: String(localized: .statsBooksCount(books.count))
        ) {
            GeometryReader { geo in
                let gaps = Double(max(books.count - 1, 0)) * 2
                HStack(spacing: StatsLayout.tight) {
                    ForEach(books) { book in
                        BookCoverPalette.color(at: BookCoverPalette.index(for: book.id))
                            .frame(width: max(0, (geo.size.width - gaps) * Double(book.sentences) / Double(total)))
                    }
                }
            }
            .frame(height: 16)
            .clipShape(Capsule())
            .accessibilityHidden(true)
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: DSSpacing.s4), GridItem(.flexible())], spacing: DSSpacing.s2
            ) {
                ForEach(books) { book in
                    HStack(spacing: DSSpacing.s2) {
                        RoundedRectangle(cornerRadius: StatsLayout.swatchRadius)
                            .fill(BookCoverPalette.color(at: BookCoverPalette.index(for: book.id)))
                            .frame(width: 10, height: 10)
                        Text(book.title).dsTextStyle(.body).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(verbatim: "\(book.sentences)").dsTextStyle(.wrapBarName)
                    }
                    .foregroundStyle(DSColor.ink)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

/// 기록 탭에서만 쓰는 길이. 디자인 토큰에 없는 그림 치수만 둔다.
private enum StatsLayout {
    /// 검은 머리를 위로 늘려 당겨 내렸을 때도 검게 보이게 하는 길이.
    static let headerBleedTop: CGFloat = -800
    static let chartLine: CGFloat = 2.5
    /// 붙어 있는 조각 사이(책 띠, 바꾸기 캡슐, 숫자와 이름).
    static let tight: CGFloat = 2
    static let segmentInset: CGFloat = 3
    static let columnGap: CGFloat = 14
    static let dayGap: CGFloat = 6
    static let swatchRadius: CGFloat = 3
}
