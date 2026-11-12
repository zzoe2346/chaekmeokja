import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct SameWordsNotFoundTests {
    @Test("LIB-04 V12 책 상세 404 → \"이 책을 찾지 못했어요\", 해보기 상세 404 → \"이 해보기를 찾지 못했어요\" / 연결 실패 → \"책을 불러오지 못했어요\"")
    func notFoundMessagesUseSameWords() async throws {
        let missingBook = BookDetailHarness(
            id: "bk_9",
            bookDetailAPI: FakeBookDetailAPI(.failure(BookDetailFixtures.notFound))
        )
        await missingBook.model.onAppear()

        #expect(missingBook.bookDetailAPI.calls == ["bk_9"])
        #expect(missingBook.model.phase == .notFound)
        #expect(missingBook.model.notFoundMessage == "이 책을 찾지 못했어요")

        let api = FakeActionsAPI(todo: [], details: [.failure(ActionDetailFixtures.notFound)])
        let missingAction = ActionDetailHarness(id: "act_9", actionsAPI: api)
        await missingAction.model.onAppear()

        #expect(api.detailCalls == ["act_9"])
        #expect(missingAction.model.phase == .notFound)
        #expect(missingAction.model.notFoundMessage == "이 해보기를 찾지 못했어요")

        // 대조군: 책 상세 연결 실패는 찾지 못함이 아니다.
        let offline = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.failure(BookDetailFixtures.offline))
        )
        await offline.model.onAppear()

        #expect(offline.model.phase == .failed)
        #expect(offline.model.failureMessage == "책을 불러오지 못했어요")
        #expect(offline.model.notFoundMessage == nil)
    }
}
