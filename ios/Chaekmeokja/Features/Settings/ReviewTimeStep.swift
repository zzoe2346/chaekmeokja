/// 알림 시간 휠의 분 단위(app-config `reviewTimeStepMinutes`). 받지 못했거나 맞지 않는 값이면 1분.
struct ReviewTimeStep: Equatable {
    let minutes: Int

    init(minutes: Int?) {
        guard let minutes, minutes > 0, minutes <= 60 else {
            self.minutes = 1
            return
        }
        self.minutes = minutes
    }

    /// 휠의 분 칸(0부터 단위씩).
    var minuteOptions: [Int] {
        Array(stride(from: 0, to: 60, by: minutes))
    }

    var text: String {
        String(localized: .settingsTimeStep(minutes))
    }

    /// 단위에 맞지 않는 값은 그 시의 0분으로 보인다.
    func aligned(_ time: ReviewTime) -> ReviewTime {
        let minute = time.minute % minutes == 0 ? time.minute : 0
        return ReviewTime(hour: time.hour, minute: minute)
    }
}
