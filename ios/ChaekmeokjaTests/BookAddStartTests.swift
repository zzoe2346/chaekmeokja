import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct BookAddStartTests {
    @Test(
        "SES-01 V7 시작 모드에서 추가 201(bk_n) → POST /sessions 본문 bookId \"bk_n\", 201 → 시트 닫힘, 다 닫힌 뒤(onDismiss) .reading. 대조군: 닫히기 전 세션 화면 없음, 보통 모드에서 201 → POST /sessions 0번"
    )
    func startModeStartsSessionWithNewBook() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = StartModeLibraryHarness(directory: directory.url)
        let sheet = try #require(await harness.openStartModeSheet())
        #expect(sheet.mode == .addAndStart)

        sheet.title = "[새 책]"
        await sheet.add()
        await BookPickerWaiting.until { !harness.model.isBookAddPresented }

        #expect(harness.bookAddAPI.callCount == 1)
        #expect(harness.sessionStartAPI.bookIds == ["bk_n"])
        #expect(harness.presented.routes.isEmpty)
        harness.model.bookAddDidDismiss()
        #expect(harness.presented.routes == [.reading(sessionId: "se_n")])

        // 대조군: 보통 모드
        let sessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_n"))
        let started = StartedSessionRecorder()
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let plain = BookAddModel(
            bookAddAPI: bookAddAPI,
            titleMaxLength: 100,
            authorMaxLength: 100,
            mode: .add,
            sessionStartAPI: sessionStartAPI,
            onStarted: { id in started.record(id) }
        )
        plain.title = "[새 책]"
        await plain.add()
        await BookPickerWaiting.settle()

        #expect(bookAddAPI.callCount == 1)
        #expect(plain.didFinish)
        #expect(sessionStartAPI.callCount == 0)
        #expect(started.ids.isEmpty)
    }

    @Test(
        "LIB-03 V8 409 BOOK_DUPLICATE details.bookId \"bk_d\" → \"그 책으로 독서 시작\" 보임, 누름 → POST /sessions 본문 bookId \"bk_d\". 대조군: 422 → 그 버튼 없음"
    )
    func duplicateOffersStartWithExistingBook() async throws {
        let sessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_d"))
        let started = StartedSessionRecorder()
        let sheet = BookAddModel(
            bookAddAPI: FakeThrowingBookAddAPI(StartModeFixtures.duplicateWithBookId),
            titleMaxLength: 100,
            authorMaxLength: 100,
            mode: .addAndStart,
            sessionStartAPI: sessionStartAPI,
            onStarted: { id in started.record(id) }
        )
        sheet.title = "[같은 책]"
        await sheet.add()

        #expect(sheet.showsStartDuplicate)
        #expect(sessionStartAPI.callCount == 0)

        await sheet.startDuplicate()
        await BookPickerWaiting.until { !started.ids.isEmpty }

        #expect(sessionStartAPI.bookIds == ["bk_d"])
        #expect(started.ids == ["se_d"])

        // 대조군: 422
        let rejected = BookAddModel(
            bookAddAPI: FakeThrowingBookAddAPI(StartModeFixtures.validation),
            titleMaxLength: 100,
            authorMaxLength: 100,
            mode: .addAndStart,
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_d")),
            onStarted: { _ in }
        )
        rejected.title = "[긴 제목]"
        await rejected.add()

        #expect(rejected.message == "입력한 내용을 확인해 주세요")
        #expect(!rejected.showsStartDuplicate)
    }
}
