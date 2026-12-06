import DesignSystem
import SwiftUI

// 시제품(proto/stats-tab). 기록 탭 시안을 앱 안에서 바꿔 보는 화면. 숫자는 모두 가짜(`StatsSample`).
// 시안 원본: Claude Design 캔버스 "인생문장 통계 탭 시안". 문구는 카탈로그에 넣지 않았다.

/// 고를 수 있는 시안. A·B·C는 캔버스 그대로, 나머지는 C 머리에 A·B 카드를 섞은 것.
enum StatsVariant: String, CaseIterable, Identifiable {
    case pick, a, b, c, cA, cB, all, future

    var id: String { rawValue }

    var label: String {
        switch self {
        case .pick: "추천"
        case .a: "A 링"
        case .b: "B 달력"
        case .c: "C 결산"
        case .cA: "C+A"
        case .cB: "C+B"
        case .all: "모두"
        case .future: "D 모으면"
        }
    }

    var usesWrapHeader: Bool { [.pick, .c, .cA, .cB, .all].contains(self) }

    var cards: [StatsCard] {
        switch self {
        case .pick: [.ring, .calendar, .feelings, .time, .books]
        case .a: [.ring, .tiles, .weekly]
        case .b: [.summary, .calendar, .feelings]
        case .c: [.timeOfDay, .books]
        case .cA: [.ring, .tiles, .weekly]
        case .cB: [.calendar, .feelings, .books]
        case .all: [.ring, .tiles, .calendar, .feelings, .weekly, .timeOfDay, .books]
        case .future: [.goals, .progress, .genre, .reminder]
        }
    }
}

enum StatsCard: Hashable {
    case ring, tiles, weekly, time, summary, calendar, feelings, timeOfDay, books
    case goals, progress, genre, reminder
}

/// 2026년 11월 가짜 기록. 캔버스 시안과 같은 숫자.
enum StatsSample {
    static let monthTitle = "2026년 11월"
    static let readDays = 14
    static let daysInMonth = 30
    static let readTime = "9시간 40분"
    static let streak = 4
    static let sentences = 63
    static let lifeSentences = 4
    static let actionsDone = 7
    static let actionsTotal = 11
    static let finishedBooks = 2
    static let sessions = 21
    static let bookCount = 5
    /// 날짜 → 그날 남긴 문장 수.
    static let perDay: [Int: Int] = [
        2: 3, 3: 5, 5: 6, 8: 4, 11: 2, 14: 7, 15: 6, 17: 4, 18: 6, 21: 2, 24: 4, 25: 6, 26: 3, 27: 5,
    ]
    /// 날짜 → 읽은 양 단계 1~3.
    static let dayLevel: [Int: Int] = [
        2: 1, 3: 2, 5: 3, 8: 2, 11: 1, 14: 3, 15: 3, 17: 2, 18: 3, 21: 1, 24: 2, 25: 3, 26: 2, 27: 3,
    ]
    /// 11월 1일은 일요일.
    static let firstWeekday = 0
    static let weekly: [(String, Int)] = [("1주", 120), ("2주", 95), ("3주", 210), ("4주", 155)]
    static let timeOfDay: [(String, Int)] = [("아침", 90), ("낮", 70), ("저녁", 260), ("밤", 160)]
    static let feelings: [(String, Int)] = [("스쳐 감", 6), ("머묾", 14), ("스며듦", 22), ("새겨짐", 17), ("인생문장", 4)]
    static let books: [(String, Int, Int)] = [
        ("데미안", 22, 0), ("아몬드", 15, 1), ("사피엔스", 12, 2), ("불편한 편의점", 9, 3), ("채식주의자", 5, 4),
    ]

    static func clock(_ minutes: Int) -> String { "\(minutes / 60):" + String(format: "%02d", minutes % 60) }
}

struct StatsView: View {
    @AppStorage("proto.statsVariant") private var variantRaw = StatsVariant.pick.rawValue

    private var variant: StatsVariant { StatsVariant(rawValue: variantRaw) ?? .pick }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                if variant.usesWrapHeader {
                    StatsWrapHeader()
                } else {
                    StatsPlainHeader(showsRange: variant == .a)
                }
                VStack(spacing: DSSpacing.s3) {
                    ForEach(variant.cards, id: \.self) { card in
                        cardView(card)
                    }
                }
                .padding(.horizontal, DSSpacing.s4)
                .padding(.top, DSSpacing.s4)
                .padding(.bottom, 96)
            }
            .dsAnimation(value: variant)
        }
        .background(DSColor.bg)
        .safeAreaInset(edge: .bottom) { picker }
    }

    private var picker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DSSpacing.s2) {
                ForEach(StatsVariant.allCases.filter { $0 != .future }) { option in
                    let isOn = option == variant
                    Button {
                        DSMotion.perform { variantRaw = option.rawValue }
                    } label: {
                        Text(verbatim: option.label)
                            .dsTextStyle(.sectionTitle)
                            .padding(.horizontal, DSSpacing.s3)
                            .frame(minHeight: 36)
                            .foregroundStyle(isOn ? DSColor.onBrand : DSColor.ink)
                            .background(isOn ? DSColor.brand : DSColor.surface, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isOn ? .isSelected : [])
                }
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s2)
        }
        .background(.ultraThinMaterial)
    }

    @ViewBuilder
    private func cardView(_ card: StatsCard) -> some View {
        switch card {
        case .ring: StatsRingHero()
        case .tiles: StatsTiles()
        case .weekly: StatsColumns(title: "주마다 읽은 시간", note: "평균 2시간 25분", rows: StatsSample.weekly)
        case .time: StatsTimeCard()
        case .summary: StatsSummaryRow()
        case .calendar: StatsCalendar()
        case .feelings: StatsFeelings()
        case .timeOfDay: StatsColumns(title: "언제 읽었나", note: "저녁에 가장 많이", rows: StatsSample.timeOfDay)
        case .books: StatsBooks()
        case .goals: StatsGoals()
        case .progress: StatsProgress()
        case .genre: StatsGenre()
        case .reminder: StatsReminderSeen()
        }
    }
}

// MARK: - 머리

private struct StatsPlainHeader: View {
    let showsRange: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            HStack {
                Text(verbatim: "기록").dsTextStyle(.tabTitle).foregroundStyle(DSColor.ink)
                Spacer()
                if showsRange {
                    HStack(spacing: 2) {
                        ForEach(["주", "월", "년"], id: \.self) { unit in
                            Text(verbatim: unit)
                                .dsTextStyle(.sectionTitle)
                                .padding(.horizontal, DSSpacing.s3)
                                .padding(.vertical, 6)
                                .foregroundStyle(unit == "월" ? DSColor.ink : DSColor.inkSecondary)
                                .background(unit == "월" ? DSColor.surface : .clear, in: Capsule())
                        }
                    }
                    .padding(3)
                    .background(DSColor.surfaceSunken, in: Capsule())
                }
            }
            StatsMonthSwitcher(color: DSColor.ink)
        }
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct StatsMonthSwitcher: View {
    let color: Color

    var body: some View {
        HStack(spacing: DSSpacing.s3) {
            Image(systemName: "chevron.left").accessibilityLabel(Text(verbatim: "지난달"))
            Text(verbatim: StatsSample.monthTitle).dsTextStyle(.itemTitle)
            Image(systemName: "chevron.right").accessibilityLabel(Text(verbatim: "다음 달"))
        }
        .foregroundStyle(color)
    }
}

/// C안 머리. 한 장 결산처럼 검은 면에 큰 숫자, 그 아래 한 달 동안 쌓인 문장 선.
private struct StatsWrapHeader: View {
    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s2) {
            HStack {
                Text(verbatim: "기록").dsTextStyle(.tabTitle)
                Spacer()
                StatsMonthSwitcher(color: DSColor.wrapOnDark.opacity(0.8))
            }
            HStack(alignment: .firstTextBaseline, spacing: DSSpacing.s2) {
                Text(verbatim: "\(StatsSample.sentences)").dsTextStyle(.wrapHero)
                Text(verbatim: "문장을 남겼어요").dsTextStyle(.wrapTitle)
            }
            .padding(.top, DSSpacing.s2)
            Text(verbatim: "책 \(StatsSample.bookCount)권, 독서 \(StatsSample.sessions)번, \(StatsSample.readTime)")
                .dsTextStyle(.note)
                .foregroundStyle(DSColor.wrapOnDark.opacity(0.75))
            StatsCumulativeChart()
                .frame(height: 84)
                .padding(.top, DSSpacing.s2)
            HStack {
                Text(verbatim: "11월 1일")
                Spacer()
                Text(verbatim: "15일")
                Spacer()
                Text(verbatim: "30일")
            }
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.wrapOnDark.opacity(0.6))
        }
        .foregroundStyle(DSColor.wrapOnDark)
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s2)
        .padding(.bottom, DSSpacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        // 검은 면을 위로 길게 깔아 상태 표시줄 밑과 당겨 내렸을 때도 검게 보이게 한다. 머리와 함께 스크롤된다.
        .background { DSColor.ink.padding(.top, -800) }
        .environment(\.colorScheme, .light)
    }
}

private struct StatsCumulativeChart: View {
    private var points: [Double] {
        var sum = 0
        return (1...StatsSample.daysInMonth).map { day in
            sum += StatsSample.perDay[day] ?? 0
            return Double(sum) / Double(StatsSample.sentences)
        }
    }

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let pts = points.enumerated().map { index, value in
                CGPoint(x: w * Double(index) / Double(points.count - 1), y: h - value * (h - 8) - 2)
            }
            let line = Path { path in
                path.move(to: pts[0])
                pts.dropFirst().forEach { path.addLine(to: $0) }
            }
            ZStack {
                Path { path in
                    path.addPath(line)
                    path.addLine(to: CGPoint(x: w, y: h))
                    path.addLine(to: CGPoint(x: 0, y: h))
                    path.closeSubpath()
                }
                .fill(DSColor.brandTintStrong.opacity(0.22))
                line.stroke(DSColor.brandTintStrong, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
                Circle().fill(DSColor.brandTintStrong).frame(width: 8, height: 8)
                    .position(x: pts[pts.count - 1].x - 4, y: pts[pts.count - 1].y)
            }
        }
        .accessibilityElement()
        .accessibilityLabel(Text(verbatim: "11월 동안 쌓인 문장 수"))
    }
}

// MARK: - 카드 틀

private struct StatsCardBox<Content: View>: View {
    var title: String?
    var note: String?
    var badge: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DSSpacing.s3) {
            if title != nil || badge != nil {
                HStack(alignment: .firstTextBaseline) {
                    if let title { Text(verbatim: title).dsTextStyle(.sectionTitle).foregroundStyle(DSColor.ink) }
                    Spacer()
                    if let note { Text(verbatim: note).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary) }
                    if let badge { StatsBadge(text: badge) }
                }
            }
            content
        }
        .padding(DSSpacing.s4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }
}

/// D 시안의 "지금 없는 데이터" 딱지.
private struct StatsBadge: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.warning)
            .padding(.horizontal, DSSpacing.s2)
            .padding(.vertical, 2)
            .background(DSColor.warningTint, in: Capsule())
    }
}

private struct StatsRing: View {
    let progress: Double
    let color: Color
    let track: Color
    var lineWidth: CGFloat = 14

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: progress)
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
    }
}

// MARK: - A안 카드

private struct StatsRingHero: View {
    var body: some View {
        HStack(spacing: DSSpacing.s5) {
            ZStack {
                StatsRing(
                    progress: Double(StatsSample.readDays) / Double(StatsSample.daysInMonth),
                    color: DSColor.brand, track: DSColor.surface.opacity(0.7))
                VStack(spacing: 0) {
                    Text(verbatim: "\(StatsSample.readDays)").dsTextStyle(.number)
                    Text(verbatim: "/ \(StatsSample.daysInMonth)일").dsTextStyle(.meta).foregroundStyle(
                        DSColor.inkSecondary)
                }
            }
            .frame(width: 128, height: 128)
            VStack(alignment: .leading, spacing: DSSpacing.s3) {
                StatsFigure(label: "읽은 날", value: "이틀에 한 번 읽었어요")
                HStack(spacing: DSSpacing.s4) {
                    StatsFigure(label: "읽은 시간", value: StatsSample.readTime)
                    StatsFigure(label: "연속", value: "\(StatsSample.streak)일째")
                }
            }
        }
        .padding(DSSpacing.s5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .foregroundStyle(DSColor.ink)
        .background(DSColor.brandTintStrong, in: RoundedRectangle(cornerRadius: DSRadius.xl))
    }
}

private struct StatsFigure: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: label).dsTextStyle(.meta).foregroundStyle(DSColor.inkSecondary)
            Text(verbatim: value).dsTextStyle(.itemTitle)
        }
    }
}

private struct StatsTiles: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
            tile("남긴 문장", "\(StatsSample.sentences)개") {
                Text(verbatim: "지난달보다 12개 더").dsTextStyle(.meta).foregroundStyle(DSColor.brand)
            }
            tile("인생문장", "\(StatsSample.lifeSentences)개") {
                Text(verbatim: "별 다섯 개 문장").dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
            }
            tile("해본 것", "\(StatsSample.actionsDone) / \(StatsSample.actionsTotal)") {
                StatsBar(fraction: Double(StatsSample.actionsDone) / Double(StatsSample.actionsTotal), height: 6)
            }
            tile("다 읽은 책", "\(StatsSample.finishedBooks)권") {
                HStack(spacing: DSSpacing.s1) {
                    ForEach([1, 2], id: \.self) { index in
                        RoundedRectangle(cornerRadius: 2).fill(BookCoverPalette.color(at: index)).frame(
                            width: 16, height: 22)
                    }
                }
            }
        }
    }

    private func tile(_ label: String, _ value: String, @ViewBuilder footer: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: DSSpacing.s1) {
            Text(verbatim: label).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
            Text(verbatim: value).dsTextStyle(.number).foregroundStyle(DSColor.ink)
            footer()
        }
        .padding(DSSpacing.s4)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }
}

private struct StatsBar: View {
    let fraction: Double
    var height: CGFloat = 8
    var color: Color = DSColor.brand

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(DSColor.surfaceSunken)
                Capsule().fill(color).frame(width: geo.size.width * fraction)
            }
        }
        .frame(height: height)
    }
}

/// 세로 막대 4개(주마다, 시간대). 가장 큰 막대만 진한 초록.
private struct StatsColumns: View {
    let title: String
    let note: String
    let rows: [(String, Int)]

    var body: some View {
        StatsCardBox(title: title, note: note) {
            StatsColumnBars(rows: rows)
        }
    }
}

/// 추천 조합의 "언제 읽었나" 카드. 주마다와 시간대를 한 카드에서 바꿔 본다.
private struct StatsTimeCard: View {
    @State private var byWeek = true

    var body: some View {
        StatsCardBox(title: "언제 읽었나", note: byWeek ? "3주에 가장 많이" : "저녁에 가장 많이") {
            HStack(spacing: 2) {
                toggle("주마다", isOn: byWeek) { byWeek = true }
                toggle("시간대", isOn: !byWeek) { byWeek = false }
            }
            .padding(3)
            .background(DSColor.surfaceSunken, in: Capsule())
            StatsColumnBars(rows: byWeek ? StatsSample.weekly : StatsSample.timeOfDay)
        }
    }

    private func toggle(_ title: String, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button {
            DSMotion.perform(DSMotion.press, action)
        } label: {
            Text(verbatim: title)
                .dsTextStyle(.sectionTitle)
                .padding(.horizontal, DSSpacing.s3)
                .frame(minHeight: 30)
                .foregroundStyle(isOn ? DSColor.ink : DSColor.inkSecondary)
                .background(isOn ? DSColor.surface : .clear, in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

private struct StatsColumnBars: View {
    let rows: [(String, Int)]

    var body: some View {
        let top = rows.map(\.1).max() ?? 1
        HStack(alignment: .bottom, spacing: 14) {
            ForEach(rows, id: \.0) { row in
                let isTop = row.1 == top
                VStack(spacing: DSSpacing.s1) {
                    Text(verbatim: StatsSample.clock(row.1))
                        .dsTextStyle(isTop ? .wrapBarName : .meta)
                        .foregroundStyle(isTop ? DSColor.brand : DSColor.inkTertiary)
                    UnevenRoundedRectangle(topLeadingRadius: 6, topTrailingRadius: 6)
                        .fill(isTop ? DSColor.brand : DSColor.brandTintStrong)
                        .frame(height: 96 * Double(row.1) / Double(top))
                    Text(verbatim: row.0).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// MARK: - B안 카드

private struct StatsSummaryRow: View {
    var body: some View {
        HStack(spacing: 0) {
            cell("읽은 시간", "9:40")
            Divider().frame(height: 36).overlay(DSColor.separator)
            cell("남긴 문장", "\(StatsSample.sentences)")
            Divider().frame(height: 36).overlay(DSColor.separator)
            cell("해본 것", "\(StatsSample.actionsDone)")
        }
        .padding(.vertical, DSSpacing.s3)
        .background(DSColor.surface, in: RoundedRectangle(cornerRadius: DSRadius.lg))
        .dsCardShadow()
    }

    private func cell(_ label: String, _ value: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: label).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
            Text(verbatim: value).dsTextStyle(.number).foregroundStyle(DSColor.ink)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct StatsCalendar: View {
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 6), count: 7)

    var body: some View {
        StatsCardBox(title: "읽은 날 \(StatsSample.readDays)일", note: "가장 길게 \(StatsSample.streak)일 이어 읽음") {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(["일", "월", "화", "수", "목", "금", "토"], id: \.self) { day in
                    Text(verbatim: day).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                }
                ForEach(0..<StatsSample.firstWeekday, id: \.self) { _ in Color.clear.frame(height: 30) }
                ForEach(1...StatsSample.daysInMonth, id: \.self) { day in
                    let level = StatsSample.dayLevel[day] ?? 0
                    Text(verbatim: "\(day)")
                        .dsTextStyle(level > 0 ? .wrapBarName : .meta)
                        .foregroundStyle(
                            level == 3 ? DSColor.onBrand : (level == 0 ? DSColor.inkTertiary : DSColor.ink)
                        )
                        .frame(maxWidth: .infinity, minHeight: 30)
                        .background(fill(level), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            HStack(spacing: DSSpacing.s1) {
                Spacer()
                Text(verbatim: "짧게")
                ForEach(1...3, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 3).fill(fill(level)).frame(width: 12, height: 12)
                }
                Text(verbatim: "길게")
            }
            .dsTextStyle(.meta)
            .foregroundStyle(DSColor.inkTertiary)
        }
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

private struct StatsFeelings: View {
    var body: some View {
        let top = StatsSample.feelings.map(\.1).max() ?? 1
        StatsCardBox(title: "남긴 문장의 울림", note: "가장 많이 스며듦") {
            VStack(spacing: DSSpacing.s2) {
                ForEach(Array(StatsSample.feelings.enumerated()), id: \.offset) { index, row in
                    HStack(spacing: DSSpacing.s2) {
                        Text(verbatim: String(repeating: "★", count: index + 1))
                            .dsTextStyle(.wrapBarName)
                            .foregroundStyle(DSColor.brand)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(width: 72, alignment: .leading)
                        Text(verbatim: row.0).dsTextStyle(.meta).foregroundStyle(DSColor.inkSecondary)
                            .frame(width: 48, alignment: .leading)
                        StatsBar(
                            fraction: Double(row.1) / Double(top), height: 14,
                            color: row.1 == top ? DSColor.brand : DSColor.brand.opacity(0.55))
                        Text(verbatim: "\(row.1)").dsTextStyle(.wrapBarName).foregroundStyle(DSColor.ink)
                            .frame(width: 24, alignment: .trailing)
                    }
                }
            }
        }
    }
}

// MARK: - C안 카드

private struct StatsBooks: View {
    var body: some View {
        StatsCardBox(title: "어느 책에서 남겼나", note: "\(StatsSample.bookCount)권") {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(StatsSample.books, id: \.0) { book in
                        BookCoverPalette.color(at: book.2)
                            .frame(width: max(0, (geo.size.width - 8) * Double(book.1) / Double(StatsSample.sentences)))
                    }
                }
            }
            .frame(height: 16)
            .clipShape(Capsule())
            LazyVGrid(
                columns: [GridItem(.flexible(), spacing: DSSpacing.s4), GridItem(.flexible())], spacing: DSSpacing.s2
            ) {
                ForEach(StatsSample.books, id: \.0) { book in
                    HStack(spacing: DSSpacing.s2) {
                        RoundedRectangle(cornerRadius: 3).fill(BookCoverPalette.color(at: book.2)).frame(
                            width: 10, height: 10)
                        Text(verbatim: book.0).dsTextStyle(.body).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(verbatim: "\(book.1)").dsTextStyle(.wrapBarName)
                    }
                    .foregroundStyle(DSColor.ink)
                }
            }
        }
    }
}

// MARK: - D 더 모으면 생기는 것

private struct StatsGoals: View {
    var body: some View {
        StatsCardBox(badge: "목표 설정") {
            HStack(spacing: DSSpacing.s4) {
                ZStack {
                    StatsRing(progress: 0.73, color: DSColor.brand, track: DSColor.brandTint, lineWidth: 10)
                        .frame(width: 112, height: 112)
                    StatsRing(
                        progress: 0.75, color: BookCoverPalette.color(at: 1), track: DSColor.surfaceSunken,
                        lineWidth: 10
                    )
                    .frame(width: 88, height: 88)
                    StatsRing(
                        progress: 0.79, color: BookCoverPalette.color(at: 2), track: DSColor.surfaceSunken,
                        lineWidth: 10
                    )
                    .frame(width: 64, height: 64)
                }
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    legend(DSColor.brand, "오늘 22 / 30분")
                    legend(BookCoverPalette.color(at: 1), "이번 주 3 / 4일")
                    legend(BookCoverPalette.color(at: 2), "올해 19 / 24권")
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: DSSpacing.s2) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(verbatim: text).dsTextStyle(.body).foregroundStyle(DSColor.ink)
        }
    }
}

private struct StatsProgress: View {
    var body: some View {
        StatsCardBox(title: "읽는 중인 책", badge: "전체 쪽수, 끝 쪽") {
            row(title: "데미안", pages: "182 / 248쪽", fraction: 0.73, color: 0, note: "이 속도면 2번 더 읽으면 끝")
            row(title: "아몬드", pages: "96 / 264쪽", fraction: 0.36, color: 1, note: nil)
        }
    }

    private func row(title: String, pages: String, fraction: Double, color: Int, note: String?) -> some View {
        HStack(spacing: DSSpacing.s3) {
            RoundedRectangle(cornerRadius: 3).fill(BookCoverPalette.color(at: color)).frame(width: 28, height: 40)
            VStack(alignment: .leading, spacing: DSSpacing.s1) {
                HStack {
                    Text(verbatim: title).dsTextStyle(.itemTitle)
                    Spacer()
                    Text(verbatim: pages).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                }
                StatsBar(fraction: fraction, color: BookCoverPalette.color(at: color))
                if let note { Text(verbatim: note).dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary) }
            }
            .foregroundStyle(DSColor.ink)
        }
    }
}

private struct StatsGenre: View {
    private let rows: [(String, Int, Color)] = [
        ("소설", 58, DSColor.brand), ("인문", 25, DSColor.brand.opacity(0.55)), ("과학", 17, DSColor.brandTintStrong),
    ]

    var body: some View {
        StatsCardBox(title: "읽은 갈래", badge: "ISBN으로 분류 받기") {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(rows, id: \.0) { row in
                        row.2.frame(width: max(0, (geo.size.width - 4) * Double(row.1) / 100))
                    }
                }
            }
            .frame(height: 14)
            .clipShape(Capsule())
            HStack(spacing: DSSpacing.s4) {
                ForEach(rows, id: \.0) { row in
                    Text(verbatim: "\(row.0) \(row.1)%").dsTextStyle(.meta).foregroundStyle(DSColor.inkSecondary)
                }
            }
        }
    }
}

private struct StatsReminderSeen: View {
    var body: some View {
        StatsCardBox(badge: "오늘의 문장 열어 봄") {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "오늘의 문장을 18일 다시 봤어요").dsTextStyle(.itemTitle).foregroundStyle(DSColor.ink)
                    Text(verbatim: "가장 많이 본 문장은 데미안에서").dsTextStyle(.meta).foregroundStyle(DSColor.inkTertiary)
                }
                Spacer()
                Text(verbatim: "60%").dsTextStyle(.number).foregroundStyle(DSColor.brand)
            }
        }
    }
}
