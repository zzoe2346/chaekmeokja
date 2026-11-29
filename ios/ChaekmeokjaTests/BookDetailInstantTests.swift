import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세(S10)를 다시 열면 불러오는 중이 보이지 않고, 기록 펴기·접기가 한 번씩 움직이는지(SEO-212).
@Suite
@MainActor
struct BookDetailInstantTests {
    private typealias Fixtures = BookDetailFixtures

    @Test("store에 bk_1 상세가 이미 있음 → 새 책 상세 init 직후 단계 loaded, 제목 그대로. 대조군: 상세가 없는 bk_2 → loading")
    func reopenSkipsLoading() async throws {
        let store = DataStore(bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(id: "bk_1"))))
        _ = try await store.loadBook(id: "bk_1")
        try #require(store.bookDetail(id: "bk_1") != nil)

        let model = BookDetailModel(id: "bk_1", store: store, openRoute: { _ in })

        #expect(model.phase == .loaded)
        #expect(model.title == "아주 작은 습관의 힘")

        // 대조군: 받은 적 없는 책
        let unknown = BookDetailModel(id: "bk_2", store: store, openRoute: { _ in })

        #expect(unknown.phase == .loading)
    }

    @Test("기록 5개인 책 \"기록 2개 더 보기\" → 기록 5줄, 움직임 1번 / \"접기\" → 기록 3줄, 움직임 1번")
    func sessionsDisclosureMovesOnce() async throws {
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(.success(Fixtures.book(sessions: Fixtures.sessions(from: 1, count: 5)))))
        await harness.model.onAppear()
        try #require(harness.model.sessionRows.count == 3)
        try #require(harness.model.moreSessionsText == "기록 2개 더 보기")

        let show = MotionCounter()
        DSMotion.$performObserver.withValue(show.observer) {
            harness.model.showAllSessions()
        }

        #expect(harness.model.sessionRows.count == 5)
        #expect(show.count == 1)

        let hide = MotionCounter()
        DSMotion.$performObserver.withValue(hide.observer) {
            harness.model.hideAllSessions()
        }

        #expect(harness.model.sessionRows.count == 3)
        #expect(hide.count == 1)
    }
}
