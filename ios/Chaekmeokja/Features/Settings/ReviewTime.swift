import Foundation

/// 알림 시각. 서버 값은 24시간 `"HH:mm"`, 화면은 12시간 "오전/오후 h:mm".
struct ReviewTime: Equatable {
    /// 0~23
    var hour: Int
    /// 0~59
    var minute: Int

    init(hour: Int, minute: Int) {
        self.hour = hour
        self.minute = minute
    }

    /// 휠의 오전·오후, 시(1~12), 분.
    init(isAfternoon: Bool, hour12: Int, minute: Int) {
        let base = hour12 % 12
        self.init(hour: isAfternoon ? base + 12 : base, minute: minute)
    }

    /// `"21:00"` 같은 값. 읽지 못하면 nil.
    init?(serverValue: String) {
        let parts = serverValue.split(separator: ":")
        guard parts.count == 2, let hour = Int(parts[0]), let minute = Int(parts[1]),
            (0..<24).contains(hour), (0..<60).contains(minute)
        else { return nil }
        self.init(hour: hour, minute: minute)
    }

    /// `"HH:mm"`(두 자리씩).
    var serverValue: String {
        String(format: "%02d:%02d", hour, minute)
    }

    var isAfternoon: Bool { hour >= 12 }

    /// 12시간제 시(1~12).
    var hour12: Int {
        let value = hour % 12
        return value == 0 ? 12 : value
    }

    /// "오후 9:00", "오전 12:30".
    var displayText: String {
        let minuteText = String(format: "%02d", minute)
        return isAfternoon
            ? String(localized: .settingsReviewTimePm(hour12, minuteText))
            : String(localized: .settingsReviewTimeAm(hour12, minuteText))
    }
}
