import SwiftUI

/// 알림 시간 휠(`v2-TimePicker`). 오전·오후, 시(1~12), 분(app-config 단위).
struct ReviewTimePicker: View {
    let model: SettingsModel

    var body: some View {
        HStack(spacing: 0) {
            Picker("오전 오후", selection: binding(\.isAfternoon)) {
                Text("오전").tag(false)
                Text("오후").tag(true)
            }
            Picker("시", selection: binding(\.hour12)) {
                ForEach(1...12, id: \.self) { Text("\($0)").tag($0) }
            }
            Picker("분", selection: binding(\.minute)) {
                ForEach(model.minuteOptions, id: \.self) { Text(String(format: "%02d", $0)).tag($0) }
            }
        }
        .pickerStyle(.wheel)
        .frame(height: 160)
    }

    /// 칸 하나를 바꾸면 나머지 칸과 합쳐 `pickTime`.
    private func binding<Value>(_ part: WritableKeyPath<Parts, Value>) -> Binding<Value> {
        Binding(
            get: { Parts(model.pickerTime)[keyPath: part] },
            set: { newValue in
                var parts = Parts(model.pickerTime)
                parts[keyPath: part] = newValue
                model.pickTime(parts.time)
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
