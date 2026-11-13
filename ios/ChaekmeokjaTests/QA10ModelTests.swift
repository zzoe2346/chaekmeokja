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
        "LIB-04 QA10-10 독서 기록 5개(최신순) → ses_1~ses_3 3줄, \"기록 2개 더 보기\" / 누르면 5줄, 그 줄 없음. 대조군: 3개 → 3줄, 그 줄 없음"
    )
    func sessionsFoldAfterThree() async throws {
        let five = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: Fixtures.sessions(from: 1, count: 5)))))
        await five.model.onAppear()
        let ids = five.model.sessionRows.map(\.id)

        #expect(ids == ["ses_1", "ses_2", "ses_3"])
        #expect(five.model.moreSessionsText == "기록 2개 더 보기")

        five.model.showAllSessions()

        #expect(five.model.sessionRows.count == 5)
        #expect(Array(five.model.sessionRows.map(\.id).prefix(3)) == ids)
        #expect(five.model.moreSessionsText == nil)

        // 대조군: 3개면 접을 것이 없다
        let three = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: Fixtures.sessions(from: 1, count: 3)))))
        await three.model.onAppear()

        #expect(three.model.sessionRows.count == 3)
        #expect(three.model.moreSessionsText == nil)
    }
}
