import APIClient
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct StatsModelTests {
    private func api() -> FakeStatsAPI {
        FakeStatsAPI(
            current: "2026-11",
            months: ["2026-11": .success(StatsFixtures.november()), "2026-10": .success(StatsFixtures.empty())])
    }

    @Test("STATS 처음 불러오기 → 이번 달(month 없이)을 받아 2026년 11월, 지난달로만 갈 수 있음. 대조군: 못 받으면 failed, 다시 해 보기로 loaded")
    func loadsCurrentMonth() async {
        let fake = api()
        let model = StatsModel(api: fake)

        await model.load()

        #expect(fake.calls == [nil])
        #expect(model.phase == .loaded)
        #expect(model.monthTitle == "2026년 11월")
        #expect(model.summaryText == "책 5권, 독서 21번, 9시간 50분")
        #expect(model.canShowPrevious)
        #expect(!model.canShowNext)
        #expect(!model.isEmpty)

        let failing = FakeStatsAPI(current: "2026-11", months: [:])
        let failed = StatsModel(api: failing)
        await failed.load()
        #expect(failed.phase == .failed)
        failing.set("2026-11", .success(StatsFixtures.november()))
        await failed.retry()
        #expect(failed.phase == .loaded)
    }

    @Test("STATS 지난달 → 2026-10을 받아 빈 달, 다음 달로 갈 수 있음 → 다음 달 → 2026-11로 돌아옴")
    func movesBetweenMonths() async {
        let fake = api()
        let model = StatsModel(api: fake)
        await model.load()

        await model.showPrevious()
        #expect(fake.calls == [nil, "2026-10"])
        #expect(model.monthTitle == "2026년 10월")
        #expect(model.isEmpty)
        #expect(!model.canShowPrevious)
        #expect(model.canShowNext)

        // 지난달이 없으면 부르지 않는다.
        await model.showPrevious()
        #expect(fake.calls == [nil, "2026-10"])

        await model.showNext()
        #expect(fake.calls == [nil, "2026-10", "2026-11"])
        #expect(model.monthTitle == "2026년 11월")
    }

    @Test("STATS 다시 보일 때 보던 달을 다시 받다 실패 → 보던 기록 그대로 loaded. 대조군: 성공하면 새 값")
    func silentReloadKeepsStats() async {
        let fake = api()
        let model = StatsModel(api: fake)
        await model.load()
        await model.showPrevious()

        fake.set("2026-10", .failure(.server(status: 500, code: "INTERNAL", message: "")))
        await model.load()
        #expect(fake.calls.last == "2026-10")
        #expect(model.phase == .loaded)
        #expect(model.stats?.month == "2026-10")

        fake.set("2026-10", .success(StatsFixtures.november(previousMonth: nil, nextMonth: "2026-11")))
        await model.load()
        #expect(model.stats?.sentenceCount == 64)
    }

    @Test("STATS 11월 → 1일은 일요일(0칸), 가장 오래 읽은 5일(70분)은 3단계, 21일(15분)은 1단계, 1일은 0. 10월 1일은 목요일(4칸)")
    func calendarLevels() async {
        let fake = api()
        let model = StatsModel(api: fake)
        await model.load()

        #expect(model.firstWeekdayOffset == 0)
        let levels = Dictionary(uniqueKeysWithValues: model.calendarDays.map { ($0.day, $0.level) })
        #expect(model.calendarDays.count == 30)
        #expect(levels[5] == 3)
        #expect(levels[21] == 1)
        #expect(levels[1] == 0)

        await model.showPrevious()
        #expect(model.firstWeekdayOffset == 4)
    }

    @Test("STATS 11월 → 주마다 막대 5개(1~7일 2시간 15분), 시간대 4개, 가장 많은 때 저녁, 울림은 스며듦이 가장 많음")
    func columnsAndNotes() async {
        let model = StatsModel(api: api())
        await model.load()

        #expect(model.weeklyColumns.map(\.label) == ["1주", "2주", "3주", "4주", "5주"])
        #expect(model.weeklyColumns.first?.seconds == 8100)
        #expect(StatsModel.clockText(seconds: 8100) == "2:15")
        #expect(model.timeOfDayColumns.map(\.label) == ["아침", "낮", "저녁", "밤"])
        #expect(StatsModel.topNote(model.timeOfDayColumns) == "저녁에 가장 많이")
        #expect(model.topFeelingNote == "가장 많이 스며듦")
        #expect(model.hasFeelings)
    }

    @Test("STATS 빈 달 → 읽은 시간 0분, 쌓인 선 모두 0, 울림 없음, 많은 때 없음")
    func emptyMonth() async {
        let model = StatsModel(api: api())
        await model.load()
        await model.showPrevious()

        #expect(model.readTimeText == "0분")
        #expect(model.cumulativeSentences.allSatisfy { $0 == 0 })
        #expect(!model.hasFeelings)
        #expect(model.topFeelingNote == nil)
        #expect(StatsModel.topNote(model.weeklyColumns) == nil)
    }
}
