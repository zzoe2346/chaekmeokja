import APIClient
import Foundation
import Synchronization

/// 기록 탭(`GET /stats/monthly`) 가짜와 가짜 달.

/// 달마다 넣은 결과를 돌려준다. `month`가 nil이면 `current` 달. 없는 달은 404.
/// 받은 `month`를 받은 순서대로 남긴다.
final class FakeStatsAPI: StatsAPI, Sendable {
    private struct State {
        var months: [String: Result<MonthlyStats, APIError>]
        var calls: [String?] = []
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let state: Mutex<State>
    private let current: String
    private let holdResponses: Bool

    init(current: String, months: [String: Result<MonthlyStats, APIError>], holdResponses: Bool = false) {
        self.current = current
        self.state = Mutex(State(months: months))
        self.holdResponses = holdResponses
    }

    var calls: [String?] { state.withLock { $0.calls } }

    /// 그 달의 결과를 바꾼다(다시 받기 확인용).
    func set(_ month: String, _ result: Result<MonthlyStats, APIError>) {
        state.withLock { $0.months[month] = result }
    }

    /// 붙잡은 응답 하나를 놓는다(먼저 온 요청부터).
    func releaseNext() {
        let next = state.withLock { $0.held.isEmpty ? nil : $0.held.removeFirst() }
        next?.resume()
    }

    var heldCount: Int { state.withLock { $0.held.count } }

    func monthlyStats(month: String?) async throws -> MonthlyStats {
        let key = month ?? current
        state.withLock { $0.calls.append(month) }
        if holdResponses {
            await withCheckedContinuation { continuation in
                state.withLock { $0.held.append(continuation) }
            }
        }
        let result = state.withLock { $0.months[key] }
        switch result {
        case .success(let stats): return stats
        case .failure(let error): throw error
        case nil: throw APIError.server(status: 404, code: "NOT_FOUND", message: "없는 달")
        }
    }
}

enum StatsFixtures {
    /// 2026년 11월(1일 일요일). 14일 읽고 문장 64개.
    static func november(previousMonth: String? = "2026-10", nextMonth: String? = nil) -> MonthlyStats {
        let perDay: [Int: (minutes: Int, sentences: Int)] = [
            2: (25, 3), 3: (40, 5), 5: (70, 6), 8: (35, 4), 11: (20, 2), 14: (65, 7), 15: (60, 6),
            17: (45, 4), 18: (55, 6), 21: (15, 2), 24: (40, 4), 25: (50, 6), 26: (30, 3), 27: (40, 6),
        ]
        let days = (1...30).map { day in
            MonthlyStats.Day(
                day: day, readSeconds: (perDay[day]?.minutes ?? 0) * 60, sentences: perDay[day]?.sentences ?? 0)
        }
        return MonthlyStats(
            month: "2026-11", timeZone: "Asia/Seoul", previousMonth: previousMonth, nextMonth: nextMonth,
            daysInMonth: 30, readDays: 14, readSeconds: days.reduce(0) { $0 + $1.readSeconds }, sessionCount: 21,
            longestStreak: 2, sentenceCount: 64, bookCount: 5, days: days,
            timeOfDay: .init(morning: 5400, afternoon: 4200, evening: 15600, night: 9600),
            feelings: [6, 14, 22, 17, 4],
            books: [
                .init(id: "bk_1", title: "데미안", sentences: 22), .init(id: "bk_2", title: "아몬드", sentences: 15),
                .init(id: "bk_3", title: "사피엔스", sentences: 12), .init(id: "bk_4", title: "불편한 편의점", sentences: 9),
                .init(id: "bk_5", title: "채식주의자", sentences: 6),
            ])
    }

    /// 아무것도 하지 않은 달.
    static func empty(
        month: String = "2026-10", daysInMonth: Int = 31, previousMonth: String? = nil, nextMonth: String? = "2026-11"
    ) -> MonthlyStats {
        MonthlyStats(
            month: month, timeZone: "Asia/Seoul", previousMonth: previousMonth, nextMonth: nextMonth,
            daysInMonth: daysInMonth, readDays: 0, readSeconds: 0, sessionCount: 0, longestStreak: 0,
            sentenceCount: 0, bookCount: 0,
            days: (1...daysInMonth).map { MonthlyStats.Day(day: $0, readSeconds: 0, sentences: 0) },
            timeOfDay: .init(morning: 0, afternoon: 0, evening: 0, night: 0), feelings: [0, 0, 0, 0, 0], books: [])
    }
}
