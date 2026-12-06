import Foundation

/// 기록 탭의 달별 기록(`GET /stats/monthly`). 날짜와 때는 사용자 시간대로 나눈 값이다.
public struct MonthlyStats: Sendable, Equatable {
    /// 하루. `day`는 1부터.
    public struct Day: Sendable, Equatable {
        public var day: Int
        public var readSeconds: Int
        public var sentences: Int

        public init(day: Int, readSeconds: Int, sentences: Int) {
            self.day = day
            self.readSeconds = readSeconds
            self.sentences = sentences
        }
    }

    /// 독서를 시작한 때별 읽은 초. 아침 5~12시, 낮 12~18시, 저녁 18~22시, 밤 22~5시.
    public struct TimeOfDay: Sendable, Equatable {
        public var morning: Int
        public var afternoon: Int
        public var evening: Int
        public var night: Int

        public init(morning: Int, afternoon: Int, evening: Int, night: Int) {
            self.morning = morning
            self.afternoon = afternoon
            self.evening = evening
            self.night = night
        }
    }

    /// 그달 문장을 남긴 책. 많이 남긴 순.
    public struct BookLine: Sendable, Equatable, Identifiable {
        public var id: String
        public var title: String
        public var sentences: Int

        public init(id: String, title: String, sentences: Int) {
            self.id = id
            self.title = title
            self.sentences = sentences
        }
    }

    /// `2026-11` 모양.
    public var month: String
    public var timeZone: String
    /// 갈 수 있는 지난달. 첫 독서 달이면 없음.
    public var previousMonth: String?
    /// 갈 수 있는 다음 달. 이번 달이면 없음.
    public var nextMonth: String?
    public var daysInMonth: Int
    public var readDays: Int
    public var readSeconds: Int
    public var sessionCount: Int
    public var longestStreak: Int
    public var sentenceCount: Int
    public var bookCount: Int
    public var days: [Day]
    public var timeOfDay: TimeOfDay
    /// 울림 1~5 단계별 문장 수(다섯 칸).
    public var feelings: [Int]
    public var books: [BookLine]

    public init(
        month: String, timeZone: String, previousMonth: String?, nextMonth: String?, daysInMonth: Int,
        readDays: Int, readSeconds: Int, sessionCount: Int, longestStreak: Int, sentenceCount: Int,
        bookCount: Int, days: [Day], timeOfDay: TimeOfDay, feelings: [Int], books: [BookLine]
    ) {
        self.month = month
        self.timeZone = timeZone
        self.previousMonth = previousMonth
        self.nextMonth = nextMonth
        self.daysInMonth = daysInMonth
        self.readDays = readDays
        self.readSeconds = readSeconds
        self.sessionCount = sessionCount
        self.longestStreak = longestStreak
        self.sentenceCount = sentenceCount
        self.bookCount = bookCount
        self.days = days
        self.timeOfDay = timeOfDay
        self.feelings = feelings
        self.books = books
    }
}

/// 기록 탭.
public protocol StatsAPI: Sendable {
    /// `month`가 없으면 이번 달.
    /// - Throws: `APIError`. 모양이 틀리거나 이번 달보다 뒤면 422 `VALIDATION_FAILED`.
    func monthlyStats(month: String?) async throws -> MonthlyStats
}

extension APIService: StatsAPI {
    public func monthlyStats(month: String?) async throws -> MonthlyStats {
        let output: Operations.statsMonthly.Output
        do {
            output = try await client.statsMonthly(query: .init(month: month))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return MonthlyStats(
                month: body.month, timeZone: body.timeZone, previousMonth: body.previousMonth,
                nextMonth: body.nextMonth, daysInMonth: Int(body.daysInMonth), readDays: Int(body.readDays),
                readSeconds: Int(body.readSeconds), sessionCount: Int(body.sessionCount),
                longestStreak: Int(body.longestStreak), sentenceCount: Int(body.sentenceCount),
                bookCount: Int(body.bookCount),
                days: body.days.map {
                    MonthlyStats.Day(day: Int($0.day), readSeconds: Int($0.readSeconds), sentences: Int($0.sentences))
                },
                timeOfDay: MonthlyStats.TimeOfDay(
                    morning: Int(body.timeOfDay.morning), afternoon: Int(body.timeOfDay.afternoon),
                    evening: Int(body.timeOfDay.evening), night: Int(body.timeOfDay.night)),
                feelings: body.feelings.map { Int($0) },
                books: body.books.map {
                    MonthlyStats.BookLine(id: $0.id, title: $0.title, sentences: Int($0.sentences))
                })
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
