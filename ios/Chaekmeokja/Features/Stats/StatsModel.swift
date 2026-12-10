import APIClient
import DesignSystem
import Foundation
import Observation

/// 기록 탭 화면 상태. 한 달의 기록(`GET /stats/monthly`)을 받아 두고, 지난달과 다음 달로 옮긴다.
/// 화면이 다시 보일 때(`load()`) 보던 달을 소리 없이 다시 받아 독서를 마친 뒤의 기록이 바로 보이게 한다.
@MainActor
@Observable
final class StatsModel {
    typealias Phase = LoadPhase

    /// 막대 하나(주마다, 시간대).
    struct Column: Equatable, Identifiable {
        let label: String
        let seconds: Int
        var id: String { label }
    }

    /// 달력 한 칸. `level` 0은 읽지 않은 날, 1~3은 그달 가장 오래 읽은 날에 견준 길이.
    struct CalendarDay: Equatable, Identifiable {
        let day: Int
        let level: Int
        var id: Int { day }
    }

    private(set) var phase: Phase = .loading
    private(set) var stats: MonthlyStats?
    /// 다른 달을 받는 중. 보던 달은 둔 채 화살표만 막는다.
    private(set) var isSwitching = false

    private let api: any StatsAPI
    /// 보려는 달. nil이면 이번 달.
    @ObservationIgnored private var month: String?
    /// 늦게 온 응답이 새 달을 덮지 않게 요청마다 올린다.
    @ObservationIgnored private var requestNumber = 0

    init(api: any StatsAPI) {
        self.api = api
    }

    /// 처음이면 불러오는 중을 보이고, 이미 있으면 같은 달을 소리 없이 다시 받는다.
    func load() async {
        await fetch(month)
    }

    func retry() async {
        phase = .loading
        await fetch(month)
    }

    var canShowPrevious: Bool { stats?.previousMonth != nil && !isSwitching }
    var canShowNext: Bool { stats?.nextMonth != nil && !isSwitching }

    func showPrevious() async {
        guard canShowPrevious, let previous = stats?.previousMonth else { return }
        await switchTo(previous)
    }

    func showNext() async {
        guard canShowNext, let next = stats?.nextMonth else { return }
        await switchTo(next)
    }

    private func switchTo(_ target: String) async {
        month = target
        // 누르는 순간 보던 달이 흐려지는 것도 움직인다. 돌아올 때는 아래 fetch가 같이 움직인다.
        DSMotion.perform(DSMotion.press) { isSwitching = true }
        await fetch(target)
    }

    private func fetch(_ target: String?) async {
        requestNumber += 1
        let number = requestNumber
        do {
            let received = try await api.monthlyStats(month: target)
            guard number == requestNumber else { return }
            // 받은 기록, 단계, 달 옮기기 반투명이 한 번에 움직인다.
            DSMotion.perform {
                stats = received
                month = received.month
                phase = .loaded
                isSwitching = false
            }
        } catch {
            guard number == requestNumber else { return }
            // 소리 없이 다시 받다 실패하면 보던 기록을 둔다. 처음이나 달을 옮기다 실패하면 다시 해 보기를 보인다.
            DSMotion.perform {
                if stats == nil || isSwitching {
                    phase = .failed
                }
                isSwitching = false
            }
        }
    }

    // MARK: - 화면에 그릴 값

    /// 읽은 날도 남긴 문장도 없는 달.
    var isEmpty: Bool { (stats?.readDays ?? 0) == 0 && (stats?.sentenceCount ?? 0) == 0 }

    /// "2026년 11월".
    var monthTitle: String {
        guard let (year, month) = Self.yearMonth(stats?.month ?? month) else { return "" }
        return String(localized: .statsMonthTitle(String(year), month))
    }

    /// 머리 아래 한 줄. "책 2권, 독서 4번, 1시간 40분".
    var summaryText: String {
        guard let stats else { return "" }
        return String(localized: .statsHeaderSummary(stats.bookCount, stats.sessionCount, readTimeText))
    }

    var readTimeText: String {
        let seconds = stats?.readSeconds ?? 0
        return seconds == 0 ? String(localized: .readTimeMinutes(0)) : ReadTime.text(seconds: seconds)
    }

    /// 0~1. 그달 날짜 중 읽은 날.
    var readDaysFraction: Double {
        guard let stats, stats.daysInMonth > 0 else { return 0 }
        return Double(stats.readDays) / Double(stats.daysInMonth)
    }

    /// 머리 선. 날마다 그날까지 쌓인 문장 수를 그달 문장 수로 나눈 값(0~1). 문장이 없으면 모두 0.
    var cumulativeSentences: [Double] {
        guard let stats else { return [] }
        let total = max(stats.sentenceCount, 1)
        var sum = 0
        return stats.days.map { day in
            sum += day.sentences
            return Double(sum) / Double(total)
        }
    }

    /// 1일이 무슨 요일인지. 일요일 0. 사용자 시간대의 달력으로 센다.
    var firstWeekdayOffset: Int {
        guard let (year, month) = Self.yearMonth(stats?.month) else { return 0 }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: stats?.timeZone ?? "") ?? .current
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)) else { return 0 }
        return calendar.component(.weekday, from: first) - 1
    }

    var calendarDays: [CalendarDay] {
        guard let stats else { return [] }
        let longest = stats.days.map(\.readSeconds).max() ?? 0
        return stats.days.map { day in
            guard day.readSeconds > 0, longest > 0 else { return CalendarDay(day: day.day, level: 0) }
            let level = Int((Double(day.readSeconds) * 3 / Double(longest)).rounded(.up))
            return CalendarDay(day: day.day, level: min(max(level, 1), 3))
        }
    }

    /// 1~7일, 8~14일, … 으로 묶은 읽은 초. 마지막 묶음은 짧을 수 있다.
    var weeklyColumns: [Column] {
        guard let stats else { return [] }
        return stride(from: 0, to: stats.days.count, by: 7).enumerated().map { index, start in
            let seconds = stats.days[start..<min(start + 7, stats.days.count)].reduce(0) { $0 + $1.readSeconds }
            return Column(label: String(localized: .statsTimeWeek(index + 1)), seconds: seconds)
        }
    }

    var timeOfDayColumns: [Column] {
        guard let time = stats?.timeOfDay else { return [] }
        return [
            Column(label: String(localized: .statsTimeMorning), seconds: time.morning),
            Column(label: String(localized: .statsTimeAfternoon), seconds: time.afternoon),
            Column(label: String(localized: .statsTimeEvening), seconds: time.evening),
            Column(label: String(localized: .statsTimeNight), seconds: time.night),
        ]
    }

    /// 가장 많이 읽은 막대 이름으로 쓴 한 줄. 모두 0이면 없음.
    static func topNote(_ columns: [Column]) -> String? {
        guard let top = columns.max(by: { $0.seconds < $1.seconds }), top.seconds > 0 else { return nil }
        return String(localized: .statsTimeTop(top.label))
    }

    /// 울림 1~5 단계 이름과 문장 수.
    var feelingRows: [(name: String, count: Int)] {
        let counts = stats?.feelings ?? []
        return FeelingCopy.levels.enumerated().map { index, level in
            (level.name, index < counts.count ? counts[index] : 0)
        }
    }

    /// 울림을 남긴 문장이 하나라도 있는지.
    var hasFeelings: Bool { feelingRows.contains { $0.count > 0 } }

    /// "가장 많이 스며듦". 같은 수면 높은 단계.
    var topFeelingNote: String? {
        guard
            let top = feelingRows.enumerated().max(by: { ($0.element.count, $0.offset) < ($1.element.count, $1.offset) }
            ),
            top.element.count > 0
        else { return nil }
        return String(localized: .statsFeelingsTop(top.element.name))
    }

    /// 막대 위 "1:05" 꼴.
    static func clockText(seconds: Int) -> String {
        let minutes = seconds / 60
        return "\(minutes / 60):" + String(format: "%02d", minutes % 60)
    }

    /// "2026-11" → (2026, 11).
    static func yearMonth(_ value: String?) -> (Int, Int)? {
        guard let parts = value?.split(separator: "-"), parts.count == 2,
            let year = Int(parts[0]), let month = Int(parts[1])
        else { return nil }
        return (year, month)
    }
}
