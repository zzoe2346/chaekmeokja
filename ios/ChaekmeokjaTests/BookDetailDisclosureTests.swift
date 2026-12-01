import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세 기록 펼침 줄과 머리 색(SEO-228).
@Suite
@MainActor
struct BookDetailDisclosureTests {
    @Test(
        "SEO-228 V4 기록 5개 → 펼침 줄 \"기록 2개 더 보기\", 접근성 값 \"접힘\" / 펴면 \"접기\", \"펼침\", 5줄 / 다시 누르면 \"기록 2개 더 보기\", \"접힘\", 3줄. 대조군: 기록 3개 → 줄 없음(nil)"
    )
    func sessionsRowExpandsAndCollapses() async throws {
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(sessions: BookDetailFixtures.sessions(from: 1, count: 5)))))
        await harness.model.onAppear()
        let model = harness.model

        #expect(model.sessionsDisclosureTitle == "기록 2개 더 보기")
        #expect(model.sessionsAccessibilityValue == "접힘")
        #expect(model.sessionRows.count == 3)

        model.showAllSessions()

        #expect(model.sessionsDisclosureTitle == "접기")
        #expect(model.sessionsAccessibilityValue == "펼침")
        #expect(model.sessionRows.count == 5)

        // 다시 누르기: 접힘
        model.hideAllSessions()

        #expect(model.sessionsDisclosureTitle == "기록 2개 더 보기")
        #expect(model.sessionsAccessibilityValue == "접힘")
        #expect(model.sessionRows.count == 3)

        // 대조군: 숨길 기록이 없으면 줄이 없다.
        let three = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(sessions: BookDetailFixtures.sessions(from: 1, count: 3)))))
        await three.model.onAppear()
        #expect(three.model.sessionsDisclosureTitle == nil)
        three.model.showAllSessions()
        #expect(three.model.sessionsDisclosureTitle == nil)
    }

    @Test("SEO-228 V5 책 bk_1 상세 머리 색 번호 → 4(서재 표지와 같은 색). 대조군: 책 bk_3 → 0")
    func headerUsesBookColor() async throws {
        let first = BookDetailHarness(
            id: "bk_1", bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(id: "bk_1"))))
        await first.model.onAppear()
        #expect(first.model.headerPaletteIndex == 4)

        // 대조군: 책마다 색이 다르다.
        let other = BookDetailHarness(
            id: "bk_3", bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(id: "bk_3"))))
        await other.model.onAppear()
        #expect(other.model.headerPaletteIndex == 0)
    }
}
