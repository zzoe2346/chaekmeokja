import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세 머리 칩 메뉴로 읽는 중과 다 읽음을 바꾸기.
@Suite
@MainActor
struct BookStatusChipMenuTests {
    @Test("읽는 중 책에서 칩 메뉴 \"다 읽음\" → PATCH status finished 1번, 칩 \"다 읽음\". 대조군: 이미 다 읽음에서 다시 \"다 읽음\" → 요청 없음")
    func chipMenuSetsStatus() async throws {
        let api = FakeBookEditAPI(updates: [.success(BookDetailFixtures.book(status: .finished))])
        let harness = BookEditHarness(book: BookDetailFixtures.book(status: .reading), bookEditAPI: api)
        await harness.model.onAppear()
        #expect(harness.model.isFinished == false)

        await harness.model.setBookStatus(.finished)

        #expect(api.updateCalls.count == 1)
        #expect(api.updateCalls.first?.status == .finished)
        #expect(harness.model.isFinished == true)
        #expect(harness.model.statusChipText == "다 읽음")

        // 대조군: 지금 상태와 같은 것을 고르면 요청하지 않는다.
        await harness.model.setBookStatus(.finished)
        #expect(api.updateCalls.count == 1)
    }
}
