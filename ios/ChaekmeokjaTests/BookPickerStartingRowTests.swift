import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 고르기에서 누른 책 줄의 돌림표(SEO-231 V2). 화면은 `startingBookId`인 줄 오른쪽에 돌림표를 그리고,
/// `isStarting` 동안 목록을 끈다. `POST /sessions`를 가짜의 문에 세워 두고 그동안과 그 뒤를 본다.
@Suite
@MainActor
struct BookPickerStartingRowTests {
    private static func picker(_ sessionStartAPI: any SessionStartAPI) -> BookPickerModel {
        BookPickerModel(
            store: DataStore(
                booksAPI: FakeBookListAPI(reading: [
                    BookPage(items: BookPickerFixtures.readingBooks(count: 3, firstLastReadAt: nil), nextCursor: nil)
                ])),
            sessionStartAPI: sessionStartAPI,
            finishedBookCount: 0
        )
    }

    @Test(
        "SEO-231 V2 책 고르기에서 bk_2를 누르고 POST /sessions 응답 전 → startingBookId \"bk_2\", isStarting true, 201 뒤 nil·false. 대조군: 누르기 전 nil, 다른 줄 bk_1·bk_3은 startingBookId가 아님",
        .timeLimit(.minutes(1))
    )
    func startingRowIsTheTappedBook() async throws {
        let gate = UploadGate()
        let api = GatedSessionStartAPI(base: FakeSessionStartAPI(.started(sessionId: "se_new")), gate: gate)
        let model = Self.picker(api)
        await model.onAppear()
        try #require(model.readingBooks.map(\.id) == ["bk_1", "bk_2", "bk_3"])

        // 대조군: 누르기 전
        #expect(model.startingBookId == nil)
        #expect(model.isStarting == false)

        let starting = Task { await model.start(bookId: "bk_2") }
        await gate.arrival()

        #expect(model.startingBookId == "bk_2")
        #expect(model.isStarting == true)
        // 대조군: 다른 줄
        #expect(model.startingBookId != "bk_1")
        #expect(model.startingBookId != "bk_3")

        gate.open()
        await starting.value

        #expect(model.startingBookId == nil)
        #expect(model.isStarting == false)
        #expect(api.base.bookIds == ["bk_2"])
    }

    @Test(
        "SEO-231 V2 (더함) bk_2 시작 응답 전 bk_3을 또 누름 → startingBookId \"bk_2\" 그대로, POST /sessions 1번 / 500 응답 → startingBookId nil, isStarting false, \"잠시 뒤에 다시 해 주세요\"",
        .timeLimit(.minutes(1))
    )
    func secondTapAndFailureKeepOrClearRow() async throws {
        let gate = UploadGate()
        let api = GatedSessionStartAPI(
            base: FakeSessionStartAPI(.failure(BookPickerFixtures.serverError)), gate: gate)
        let model = Self.picker(api)
        await model.onAppear()

        let starting = Task { await model.start(bookId: "bk_2") }
        await gate.arrival()
        try #require(model.startingBookId == "bk_2")

        await model.start(bookId: "bk_3")

        #expect(model.startingBookId == "bk_2")
        #expect(model.isStarting == true)

        gate.open()
        await starting.value

        #expect(api.base.bookIds == ["bk_2"])
        #expect(model.startingBookId == nil)
        #expect(model.isStarting == false)
        #expect(model.message == "잠시 뒤에 다시 해 주세요")
    }
}
