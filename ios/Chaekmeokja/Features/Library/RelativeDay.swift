import Foundation

/// 서재의 상대 날짜. 사용자 기기 시간대로 날을 센다.
enum RelativeDay {
    /// 같은 날 "오늘", 하루 전 "어제", 2~6일 전 "N일 전", 그 앞은 "M월 d일", 해가 다르면 "yyyy년 M월 d일".
    static func text(for date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let days =
            calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now))
            .day ?? 0
        switch days {
        case ...0: return String(localized: .libraryDayToday)
        case 1: return String(localized: .libraryDayYesterday)
        case 2...6: return String(localized: .libraryDayDaysAgo(days))
        default:
            return dayText(for: date, now: now, timeZone: timeZone)
        }
    }

    /// 날짜 칸: "M월 d일", 해가 다르면 "yyyy년 M월 d일". 사용자 기기 시간대로 센다.
    static func dayText(for date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let nowYear = calendar.component(.year, from: now)
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        if parts.year == nowYear {
            return String(localized: .libraryDayMonthDay(month, day))
        }
        return String(localized: .libraryDayYearMonthDay(String(parts.year ?? 0), month, day))
    }
}
