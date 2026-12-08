/// 읽은 시간 표기(결산 숫자 칸, 기록 탭, 결산 공유).
enum ReadTime {
    /// 60초 미만 "1분 미만", 1시간 미만 "N분"(버림), 그 위 "N시간 M분"(M이 0이면 "N시간").
    static func text(seconds: Int) -> String {
        if seconds < 60 { return String(localized: .readTimeUnderMinute) }
        let minutes = seconds / 60
        if minutes < 60 { return String(localized: .readTimeMinutes(minutes)) }
        let hours = minutes / 60
        let rest = minutes % 60
        return rest == 0
            ? String(localized: .readTimeHours(hours))
            : String(localized: .readTimeHoursMinutes(hours, rest))
    }
}
