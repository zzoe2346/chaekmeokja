import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세 더 보기 메뉴의 상태 바꾸기 아이콘(SEO-231 V7).
@Suite
@MainActor
struct BookDetailMenuIconTests {
    @Test(
        "SEO-231 V7 다 읽은 책 메뉴 \"다시 읽는 중으로\" → 아이콘 arrow.uturn.backward.circle. 대조군: 읽는 중 책 \"다 읽음으로 표시\" → checkmark.circle, 상태를 바꾸면 아이콘도 바뀜"
    )
    func menuStatusIconFollowsStatus() async throws {
        let finished = BookEditHarness(
            book: BookDetailFixtures.book(status: .finished), bookEditAPI: FakeBookEditAPI(updates: []))
        await finished.model.onAppear()

        #expect(finished.model.menuStatusTitle == "다시 읽는 중으로")
        #expect(finished.model.menuStatusIcon == "arrow.uturn.backward.circle")

        // 대조군: 읽는 중 책, 그리고 상태 바꾸기
        let api = FakeBookEditAPI(updates: [
            .success(BookDetailFixtures.book(status: .finished)),
            .success(BookDetailFixtures.book(status: .reading)),
        ])
        let reading = BookEditHarness(book: BookDetailFixtures.book(status: .reading), bookEditAPI: api)
        await reading.model.onAppear()

        #expect(reading.model.menuStatusTitle == "다 읽음으로 표시")
        #expect(reading.model.menuStatusIcon == "checkmark.circle")

        await reading.model.toggleBookStatus()

        #expect(reading.model.menuStatusTitle == "다시 읽는 중으로")
        #expect(reading.model.menuStatusIcon == "arrow.uturn.backward.circle")

        await reading.model.toggleBookStatus()

        #expect(reading.model.menuStatusIcon == "checkmark.circle")
    }
}
