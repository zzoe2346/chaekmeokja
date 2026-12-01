import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 중(S05) 위 책 표지와 시계 글자(SEO-232 V1). 세션을 받기 전에는 "--:--"와 표지 없음, 받은 뒤 시각과 그 책 색.
@MainActor
@Suite
struct SessionReadingTimerCoverTests {
    @Test(
        "SEO-232 V1 독서 중 세션 응답을 막아 둠 → timerText \"--:--\", bookPaletteIndex nil / 응답(startedAt + 47분 18초) → \"47:18\", bookPaletteIndex == index(for: bk_1). 대조군: bk_3 세션 → index(for: bk_3)",
        .timeLimit(.minutes(1))
    )
    func timerAndCoverFollowSession() async {
        let gate = UploadGate()
        let clock = CleanupClock(ReadingFixtures.afterStart(minutes: 47, seconds: 18))
        let held = Self.model(
            api: HeldReadingSessionAPI(gate: gate, session: Self.openSession(bookId: "bk_1")), clock: clock)

        #expect(held.timerText == "--:--")
        #expect(held.bookPaletteIndex == nil)

        let appear = Task { await held.onAppear() }
        await gate.arrival()

        #expect(held.timerText == "--:--")
        #expect(held.bookPaletteIndex == nil)

        gate.open()
        await appear.value

        #expect(held.timerText == "47:18")
        #expect(held.timerText == held.elapsedText)
        #expect(held.bookPaletteIndex == BookCoverPalette.index(for: "bk_1"))

        clock.set(ReadingFixtures.afterStart(hours: 1, minutes: 2, seconds: 3))

        #expect(held.timerText == "1:02:03")

        // 대조군: 다른 책의 세션이면 그 책 색. 두 책의 색 번호는 다르다.
        #expect(BookCoverPalette.index(for: "bk_1") != BookCoverPalette.index(for: "bk_3"))
        let openGate = UploadGate()
        openGate.open()
        let other = Self.model(
            api: HeldReadingSessionAPI(gate: openGate, session: Self.openSession(bookId: "bk_3")), clock: clock)
        await other.onAppear()

        #expect(other.bookPaletteIndex == BookCoverPalette.index(for: "bk_3"))
    }

    @Test(
        "SEO-232 V1 독서 중 세션 조회가 오프라인 → timerText \"--:--\", bookPaletteIndex nil, 오류 문구 있음. 대조군: 다시 받으면 \"10:00\", 색 번호 있음"
    )
    func offlineKeepsPlaceholder() async {
        let clock = CleanupClock(ReadingFixtures.afterStart(minutes: 10))
        let sessionAPI = FakeSessionReadingAPI(session: [
            .failure(ReadingFixtures.offline), .success(ReadingFixtures.session(status: .open)),
        ])
        let harness = ReadingHarness(sessionAPI: sessionAPI, clock: clock)

        await harness.model.onAppear()

        #expect(harness.model.message != nil)
        #expect(harness.model.timerText == "--:--")
        #expect(harness.model.bookPaletteIndex == nil)

        // 대조군: 다시 들어와 받으면 바뀐다.
        await harness.model.onAppear()

        #expect(harness.sessionAPI.sessionCalls == ["se_1", "se_1"])
        #expect(harness.model.timerText == "10:00")
        #expect(harness.model.bookPaletteIndex == BookCoverPalette.index(for: "bk_1"))
    }

    // MARK: - 도우미

    private static func openSession(bookId: String) -> ReadingSession {
        ReadingSession(
            id: ReadingFixtures.sessionId,
            bookId: bookId,
            status: .open,
            startedAt: ReadingFixtures.startedAt,
            endedAt: nil,
            photoCount: 0
        )
    }

    private static func model(api: HeldReadingSessionAPI, clock: CleanupClock) -> ReadingModel {
        ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: api,
            store: DataStore(
                bookDetailAPI: FakeBookDetailAPI(
                    .success(BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)),
                    .success(BookDetailFixtures.book(id: "bk_3", title: ReadingFixtures.bookTitle))
                )),
            uploadQueue: nil,
            now: { clock.now },
            onRoute: { _ in },
            onNotFound: {}
        )
    }
}

/// `GET /sessions/{id}`를 문이 열릴 때까지 붙잡는 가짜. 문에 닿은 것은 `UploadGate.arrival()`로 안다.
private final class HeldReadingSessionAPI: SessionReadingAPI, Sendable {
    private let gate: UploadGate
    private let session: ReadingSession

    init(gate: UploadGate, session: ReadingSession) {
        self.gate = gate
        self.session = session
    }

    func session(id: String) async throws -> ReadingSession {
        await gate.wait()
        return session
    }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        throw ReadingFixtures.noReply
    }
}
