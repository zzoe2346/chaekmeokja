import SwiftUI

/// S17의 알림 시간 휠. 고르면 `SettingsModel.pickTime`.
struct ReviewTimePicker: View {
    let model: SettingsModel

    var body: some View {
        ReviewTimeWheel(
            time: Binding(get: { model.pickerTime }, set: { model.pickTime($0) }),
            minuteOptions: model.minuteOptions
        )
    }
}

/// 알림 시간 휠(`v2-TimePicker`). 오전·오후, 시(1~12), 분(app-config 단위). S17과 S11 알림 묻기가 같이 쓴다.
struct ReviewTimeWheel: View {
    @Binding var time: ReviewTime
    let minuteOptions: [Int]

    var body: some View {
        HStack(spacing: 0) {
            Picker(String(localized: .settingsPickerAmPm), selection: binding(\.isAfternoon)) {
                Text(.settingsPickerAm).tag(false)
                Text(.settingsPickerPm).tag(true)
            }
            Picker(String(localized: .settingsPickerHour), selection: binding(\.hour12)) {
                ForEach(1...12, id: \.self) { Text(verbatim: "\($0)").tag($0) }
            }
            Picker(String(localized: .settingsPickerMinute), selection: binding(\.minute)) {
                ForEach(minuteOptions, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }
        }
        // 높이를 고정하지 않는다. 큰 글자에서 휠 글자가 잘리지 않게 한다(H-12).
        .pickerStyle(.wheel)
    }

    /// 칸 하나를 바꾸면 나머지 칸과 합쳐 `time`에 쓴다.
    private func binding<Value>(_ part: WritableKeyPath<Parts, Value>) -> Binding<Value> {
        Binding(
            get: { Parts(time)[keyPath: part] },
            set: { newValue in
                var parts = Parts(time)
                parts[keyPath: part] = newValue
                time = parts.time
            }
        )
    }

    private struct Parts {
        var isAfternoon: Bool
        var hour12: Int
        var minute: Int

        init(_ time: ReviewTime) {
            isAfternoon = time.isAfternoon
            hour12 = time.hour12
            minute = time.minute
        }

        var time: ReviewTime { ReviewTime(isAfternoon: isAfternoon, hour12: hour12, minute: minute) }
    }
}
