import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct CountsAndLinesTests {
    private typealias Actions = ActionListFixtures

    @Test(
        "MY-06 V4 counts {todo: 3, done: 4} → \"해볼 것 3개\", \"해본 것 4개\" / counts {0, 2} → \"해볼 것 0개\", \"해본 것 2개\""
    )
    func actionHeadersHaveUnit() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Actions.page(Actions.todos(from: 1, count: 3), todo: 3, done: 4))],
            done: [.success(Actions.page(Actions.dones(from: 1, count: 4), todo: 3, done: 4))]
        )
        let harness = ActionListHarness(actionsAPI: api)

        await harness.model.appear()

        #expect(harness.model.todoHeader == "해볼 것 3개")
        #expect(harness.model.doneHeader == "해본 것 4개")

        // 해볼 것 0개, 해본 것 2개
        let zeroAPI = FakeActionsAPI(
            todo: [.success(Actions.page([], todo: 0, done: 2))],
            done: [.success(Actions.page(Actions.dones(from: 1, count: 2), todo: 0, done: 2))]
        )
        let zero = ActionListHarness(actionsAPI: zeroAPI)

        await zero.model.appear()

        #expect(zero.model.todoHeader == "해볼 것 0개")
        #expect(zero.model.doneHeader == "해본 것 2개")
    }

    @Test("IOS-20 V5 문장 4개인 읽는 책 → 표지 \"문장 4개\" / 1개 → \"문장 1개\"")
    func coverCaptionHasUnit() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let books = [
            Book(id: "bk_4", title: "책 4", author: nil, highlightCount: 4),
            Book(id: "bk_1", title: "책 1", author: nil, highlightCount: 1),
        ]
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: books, readingBookTotal: 2),
            booksAPI: FakeBookListAPI(),
            directory: directory.url
        )

        await harness.model.onAppear()

        let covers = harness.model.coverBooks
        let four = try #require(covers.first { $0.id == "bk_4" })
        #expect(four.captionText == "문장 4개")
        let one = try #require(covers.first { $0.id == "bk_1" })
        #expect(one.captionText == "문장 1개")
    }

    @Test(
        "LIB-05 V7 책 지우기 409 BOOK_HAS_OPEN_SESSION → 알림 제목 \"지금 이 책으로 독서하고 있어요\", 본문 \"독서를 끝낸 뒤에 지울 수 있어요\". 대조군: 500 → 알림 없음, \"지우지 못했어요. 다시 해 주세요\""
    )
    func openSessionAlertWording() async throws {
        let openAPI = FakeBookEditAPI(deletes: [BookEditFixtures.openSession])
        let open = BookEditHarness(bookEditAPI: openAPI)
        await open.model.onAppear()
        open.model.startDelete()
        await open.model.confirmDelete()

        #expect(openAPI.deleteCalls == ["bk_1"])
        let alert = try #require(open.model.openSessionAlert)
        #expect(alert.title == "지금 이 책으로 독서하고 있어요")
        #expect(alert.message == "독서를 끝낸 뒤에 지울 수 있어요")

        // 대조군: 500
        let failAPI = FakeBookEditAPI(deletes: [
            APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
        ])
        let fail = BookEditHarness(bookEditAPI: failAPI)
        await fail.model.onAppear()
        fail.model.startDelete()
        await fail.model.confirmDelete()

        #expect(failAPI.deleteCalls == ["bk_1"])
        #expect(fail.model.openSessionAlert == nil)
        #expect(fail.model.deleteError == "지우지 못했어요. 다시 해 주세요")
    }
}
