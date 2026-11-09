import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct SettingsTimePickerTests {
    @Test(
        "SET-01 V12 단위 30 → 분 칸 00·30 / 15 → 00·15·30·45. 오후 10:30 → \"22:30\"과 timeZone / 오전 12:00 → \"00:00\" / 바꾸지 않고 닫음 → PATCH 0번"
    )
    func pickerStepsAndSendsChangedTime() async throws {
        // 단위 30
        let thirty = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30)
        #expect(thirty.model.minuteOptions == [0, 30])
        #expect(thirty.model.timeStepText == "30분 단위로 고를 수 있어요")

        // 단위 15
        let fifteen = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 15)
        #expect(fifteen.model.minuteOptions == [0, 15, 30, 45])
        #expect(fifteen.model.timeStepText == "15분 단위로 고를 수 있어요")

        // 오후 10:30 고르고 닫음
        let evening = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30, saved: "22:30")
        evening.model.openTimePicker()
        #expect(evening.model.isTimePickerOpen == true)
        evening.model.pickTime(ReviewTime(isAfternoon: true, hour12: 10, minute: 30))
        await evening.model.closeTimePicker()

        #expect(evening.model.isTimePickerOpen == false)
        #expect(
            evening.settingsAPI.calls == [
                SettingsChange(reviewTime: "22:30", timeZone: TimeZone.current.identifier)
            ])

        // 오전 12:00 고르고 닫음
        let midnight = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30, saved: "00:00")
        midnight.model.openTimePicker()
        midnight.model.pickTime(ReviewTime(isAfternoon: false, hour12: 12, minute: 0))
        await midnight.model.closeTimePicker()

        #expect(
            midnight.settingsAPI.calls == [
                SettingsChange(reviewTime: "00:00", timeZone: TimeZone.current.identifier)
            ])

        // 바꾸지 않고 닫음
        let unchanged = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30)
        unchanged.model.openTimePicker()
        await unchanged.model.closeTimePicker()

        #expect(unchanged.model.isTimePickerOpen == false)
        #expect(unchanged.settingsAPI.callCount == 0)
    }

    @Test("SET-01 V12b 오후 12:30 고르고 닫음 → reviewTime \"12:30\" / 오전 12:30 → \"00:30\"")
    func noonAndMidnightHalfHour() async throws {
        // 오후 12:30
        let noon = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30, saved: "12:30")
        noon.model.openTimePicker()
        noon.model.pickTime(ReviewTime(isAfternoon: true, hour12: 12, minute: 30))
        await noon.model.closeTimePicker()

        #expect(
            noon.settingsAPI.calls == [
                SettingsChange(reviewTime: "12:30", timeZone: TimeZone.current.identifier)
            ])

        // 오전 12:30
        let midnight = await SettingsTimePickerHarness.loaded(reviewTime: "21:00", step: 30, saved: "00:30")
        midnight.model.openTimePicker()
        midnight.model.pickTime(ReviewTime(isAfternoon: false, hour12: 12, minute: 30))
        await midnight.model.closeTimePicker()

        #expect(
            midnight.settingsAPI.calls == [
                SettingsChange(reviewTime: "00:30", timeZone: TimeZone.current.identifier)
            ])
    }

    @Test("SET-01 V13 지금 값 \"21:10\", 단위 30 → 휠이 오후 9:00")
    func offStepTimeOpensAtHour() async throws {
        let harness = await SettingsTimePickerHarness.loaded(reviewTime: "21:10", step: 30)

        harness.model.openTimePicker()

        #expect(harness.model.pickerTime == ReviewTime(hour: 21, minute: 0))
        #expect(harness.model.pickerTime.displayText == "오후 9:00")
    }

    @Test("SET-01 V13b 지금 값 \"21:40\", 단위 30 → 휠이 오후 9:00(오후 9:30도 10:00도 아님)")
    func offStepTimeDoesNotRound() async throws {
        let harness = await SettingsTimePickerHarness.loaded(reviewTime: "21:40", step: 30)

        harness.model.openTimePicker()

        #expect(harness.model.pickerTime == ReviewTime(hour: 21, minute: 0))
        #expect(harness.model.pickerTime != ReviewTime(hour: 21, minute: 30))
        #expect(harness.model.pickerTime != ReviewTime(hour: 22, minute: 0))
        #expect(harness.model.pickerTime.displayText == "오후 9:00")
    }
}
