import Foundation
import Testing

@testable import Chaekmeokja

@Suite
struct RelativeDayTests {
    private static let seoul = TimeZone(identifier: "Asia/Seoul")!
    /// 2026-11-08 10:00(Asia/Seoul)
    private static let now = date("2026-11-08T10:00:00+09:00")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func text(_ iso: String) -> String {
        RelativeDay.text(for: date(iso), now: now, timeZone: seoul)
    }

    @Test(
        "LIB-01 V21 고정 시계 2026-11-08 10:00(Asia/Seoul)에서 상대 날짜: 같은 날 → \"오늘\", 11-07 → \"어제\", 11-05 → \"3일 전\", 11-01 → \"11월 1일\", 2025-12-31 → \"2025년 12월 31일\". 대조군: 2026-11-07T23:30+09:00(UTC로는 11-07 14:30)과 2026-11-07T00:30+09:00(UTC로는 11-06) → 둘 다 \"어제\"(기기 시간대로 센다)"
    )
    func countsDaysInDeviceTimeZone() {
        #expect(Self.text("2026-11-08T00:10:00+09:00") == "오늘")
        #expect(Self.text("2026-11-07T12:00:00+09:00") == "어제")
        #expect(Self.text("2026-11-05T12:00:00+09:00") == "3일 전")
        #expect(Self.text("2026-11-01T12:00:00+09:00") == "11월 1일")
        #expect(Self.text("2025-12-31T12:00:00+09:00") == "2025년 12월 31일")

        // 대조군: UTC 날짜와 기기 날짜가 다른 두 시각
        #expect(Self.text("2026-11-07T23:30:00+09:00") == "어제")
        #expect(Self.text("2026-11-07T00:30:00+09:00") == "어제")
    }
}
