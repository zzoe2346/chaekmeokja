import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// QA10(2026-11-13 시뮬레이터 둘째) 디자인 1~6 중 모델로 확인하는 것.
@Suite
@MainActor
struct QA10ModelTests {
    private typealias Fixtures = BookDetailFixtures

    @Test(
        "LIB-01 QA10-09 최근 문장 출처 → bookTitle \"데미안\", page 12 → \"데미안, 12쪽\" / page nil → \"데미안\" / bookTitle nil(옛 서버) → nil"
    )
    func recentHighlightSource() {
        #expect(
            LibraryModel.sourceText(.init(id: "hl_1", text: "문장", bookTitle: "데미안", page: 12)) == "데미안, 12쪽")
        #expect(LibraryModel.sourceText(.init(id: "hl_2", text: "문장", bookTitle: "데미안", page: nil)) == "데미안")
        #expect(LibraryModel.sourceText(.init(id: "hl_3", text: "문장")) == nil)
    }

    @Test(
        "LIB-04 QA10-10 기준 60초, 세션 30초·문장 0 / 59초·문장 0 / 30초·문장 1 / 60초·문장 0 → 독서 기록 2줄(ses_3, ses_4), \"짧은 기록 2개 보기\" / 누르면 4줄, 그 줄 없음. 대조군: 기준 nil → 4줄, 그 줄 없음"
    )
    func shortSessionsFold() async throws {
        let sessions = [
            Fixtures.session(
                "ses_1", startedAt: Fixtures.date("2026-11-07T03:00:00Z"), readSeconds: 30, highlightCount: 0),
            Fixtures.session(
                "ses_2", startedAt: Fixtures.date("2026-11-07T02:00:00Z"), readSeconds: 59, highlightCount: 0),
            Fixtures.session(
                "ses_3", startedAt: Fixtures.date("2026-11-07T01:00:00Z"), readSeconds: 30, highlightCount: 1),
            Fixtures.session(
                "ses_4", startedAt: Fixtures.date("2026-11-07T00:00:00Z"), readSeconds: 60, highlightCount: 0),
        ]
        let book = Fixtures.book(sessions: sessions, sessionTotal: 4)

        let folded = BookDetailHarness(bookDetailAPI: FakeBookDetailAPI(.success(book)), shortSessionSeconds: 60)
        await folded.model.onAppear()

        #expect(folded.model.sessionRows.map(\.id) == ["ses_3", "ses_4"])
        #expect(folded.model.shortSessionsText == "짧은 기록 2개 보기")

        folded.model.showShortSessions()

        #expect(folded.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3", "ses_4"])
        #expect(folded.model.shortSessionsText == nil)

        // 대조군: 옛 캐시라 기준이 없으면 접지 않는다
        let plain = BookDetailHarness(bookDetailAPI: FakeBookDetailAPI(.success(book)))
        await plain.model.onAppear()

        #expect(plain.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3", "ses_4"])
        #expect(plain.model.shortSessionsText == nil)
    }
}
