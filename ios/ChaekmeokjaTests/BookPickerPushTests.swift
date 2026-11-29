import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 고르기 시트의 "새 책 추가"가 시트를 바꾸지 않고 시트 안 스택에 책 추가를 쌓는지 화면 모델로 본다(SEO-209, ADR 0039).
@Suite
@MainActor
struct BookPickerPushTests {
    @Test(
        "SEO-209 V3 책 있는 서재 독서 시작 → 책 고르기 \"새 책 추가\" → 고르기 시트 그대로, 시트 안 path [.bookAdd], 쌓인 책 추가 시작 모드, 서재 책 추가 시트 없음. 대조군: 누르기 전 path [], bookAdd nil"
    )
    func addNewBookPushesInsidePicker() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(directory: directory.url)
        let picker = try #require(await harness.openPicker())
        #expect(harness.model.isBookPickerPresented == true)

        // 대조군: 누르기 전에는 아무것도 쌓이지 않았다.
        #expect(picker.path == [])
        #expect(picker.bookAdd == nil)

        picker.addNewBook()
        await BookPickerWaiting.settle()

        #expect(harness.model.isBookPickerPresented == true)
        #expect(picker.path == [.bookAdd])
        let bookAdd = try #require(picker.bookAdd)
        #expect(bookAdd.mode == .addAndStart)
        #expect(harness.model.isBookAddPresented == false)
        #expect(harness.model.bookAdd == nil)
    }

    @Test(
        "SEO-209 V4 쌓인 책 추가에 제목 \"[쓰던 제목]\" 적고 뒤로(path []) → 고르기 시트 그대로, 다시 \"새 책 추가\" → path [.bookAdd], 제목 그대로. 대조군: 고르기 시트를 닫고 독서 시작을 다시 누름 → path [], 새 책 추가 제목 \"\""
    )
    func backThenAddAgainKeepsTitle() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(directory: directory.url)
        let picker = try #require(await harness.openPicker())

        picker.addNewBook()
        let first = try #require(picker.bookAdd)
        first.title = "[쓰던 제목]"

        // 왼쪽 가장자리 손짓이나 뒤로 단추: 스택이 경로를 비운다.
        picker.path = []
        await BookPickerWaiting.settle()

        #expect(harness.model.isBookPickerPresented == true)
        #expect(harness.model.isBookAddPresented == false)

        picker.addNewBook()
        await BookPickerWaiting.settle()

        #expect(picker.path == [.bookAdd])
        #expect(picker.bookAdd?.title == "[쓰던 제목]")
        #expect(picker.bookAdd?.mode == .addAndStart)

        // 대조군: 고르기 시트를 닫고 다시 열면 새 고르기, 새 책 추가.
        harness.model.isBookPickerPresented = false
        harness.model.bookPickerDidDismiss()
        #expect(harness.model.isBookAddPresented == false)
        #expect(harness.presented.routes.isEmpty)

        harness.model.startReading()
        let again = try #require(harness.model.bookPicker)
        await again.onAppear()
        #expect(harness.model.isBookPickerPresented == true)
        #expect(again.path == [])

        again.addNewBook()
        await BookPickerWaiting.settle()

        #expect(again.path == [.bookAdd])
        #expect(again.bookAdd?.title == "")
    }

    @Test(
        "SEO-209 V5 쌓인 책 추가에서 추가 201(bk_n) → POST /sessions bookId \"bk_n\", 201 → 고르기 시트 닫힘, 다 닫힌 뒤(onDismiss) .reading(\"se_n\"), 책 추가 시트 안 뜸. 대조군: 닫히기 전 세션 화면 없음"
    )
    func pushedBookAddStartsSessionAfterPickerCloses() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let harness = BookPickerPushHarness(
            bookAddAPI: bookAddAPI,
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_n")),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())
        picker.addNewBook()
        let sheet = try #require(picker.bookAdd)

        sheet.title = "[새 책]"
        await sheet.add()
        await BookPickerWaiting.until { !harness.model.isBookPickerPresented }
        await BookPickerWaiting.settle()

        #expect(bookAddAPI.callCount == 1)
        #expect(harness.sessionStartAPI.bookIds == ["bk_n"])
        #expect(harness.model.isBookPickerPresented == false)
        // 대조군: 고르기 시트가 내려가는 동안에는 세션 화면을 올리지 않는다.
        #expect(harness.presented.routes.isEmpty)

        harness.model.bookPickerDidDismiss()

        #expect(harness.presented.routes == [.reading(sessionId: "se_n")])
        #expect(harness.model.isBookAddPresented == false)
    }

    @Test(
        "SEO-209 V6 쌓인 책 추가에서 409 BOOK_DUPLICATE(bk_d) → \"책 보기\" → 고르기 시트 닫힘, 다 닫힌 뒤 서재 path [.book(\"bk_d\")], 세션 화면 없음. 대조군: 409만으로는 고르기 시트 그대로, path [.bookAdd], 서재 path []"
    )
    func pushedDuplicateOpensBookInLibraryStack() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(
            bookAddAPI: FakeThrowingBookAddAPI(StartModeFixtures.duplicateWithBookId),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_d")),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())
        picker.addNewBook()
        let sheet = try #require(picker.bookAdd)

        sheet.title = "[같은 책]"
        await sheet.add()

        #expect(sheet.showsOpenDuplicate)
        // 대조군: 409 안내만으로는 아무 데도 가지 않는다.
        #expect(harness.model.isBookPickerPresented == true)
        #expect(picker.path == [.bookAdd])
        #expect(harness.model.path == [])

        sheet.openDuplicate()
        await BookPickerWaiting.settle()

        #expect(harness.model.isBookPickerPresented == false)
        harness.model.bookPickerDidDismiss()

        #expect(harness.model.path == [.book("bk_d")])
        #expect(harness.presented.routes.isEmpty)
        #expect(harness.sessionStartAPI.callCount == 0)
        #expect(harness.model.isBookAddPresented == false)
    }

    @Test(
        "SEO-209 V7 쌓인 책 추가에서 409 BOOK_DUPLICATE(bk_d) → \"그 책으로 독서 시작\" → POST /sessions bookId \"bk_d\", 고르기 시트 닫힘, 다 닫힌 뒤 .reading(\"se_d\"). 대조군: 닫히기 전 세션 화면 없음"
    )
    func pushedDuplicateStartsSessionAfterPickerCloses() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(
            bookAddAPI: FakeThrowingBookAddAPI(StartModeFixtures.duplicateWithBookId),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_d")),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())
        picker.addNewBook()
        let sheet = try #require(picker.bookAdd)

        sheet.title = "[같은 책]"
        await sheet.add()
        #expect(sheet.showsStartDuplicate)
        #expect(harness.sessionStartAPI.callCount == 0)

        await sheet.startDuplicate()
        await BookPickerWaiting.until { !harness.model.isBookPickerPresented }
        await BookPickerWaiting.settle()

        #expect(harness.sessionStartAPI.bookIds == ["bk_d"])
        #expect(harness.model.isBookPickerPresented == false)
        // 대조군: 고르기 시트가 내려가는 동안에는 세션 화면을 올리지 않는다.
        #expect(harness.presented.routes.isEmpty)

        harness.model.bookPickerDidDismiss()

        #expect(harness.presented.routes == [.reading(sessionId: "se_d")])
        #expect(harness.model.isBookAddPresented == false)
    }

    @Test(
        "SEO-209 V8 책을 눌러 시작 요청 중(isStarting) \"새 책 추가\" → path [] 그대로, 쌓인 책 추가 없음, 고르기 시트 그대로. 대조군: 요청이 연결 실패로 끝난 뒤 \"새 책 추가\" → path [.bookAdd]",
        .timeLimit(.minutes(1))
    )
    func addNewBookWhileStartingDoesNotPush() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(
            sessionStartAPI: FakeSessionStartAPI(holdFirst: true, .failure(BookPickerFixtures.offline)),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())

        let starting = Task { await picker.start(bookId: "bk_1") }
        await BookPickerWaiting.until { harness.sessionStartAPI.callCount == 1 }
        #expect(picker.isStarting == true)

        picker.addNewBook()
        await BookPickerWaiting.settle()

        #expect(picker.path == [])
        #expect(picker.bookAdd == nil)
        #expect(harness.model.isBookPickerPresented == true)
        #expect(harness.model.isBookAddPresented == false)

        harness.sessionStartAPI.release()
        await starting.value
        #expect(picker.isStarting == false)
        #expect(harness.presented.routes.isEmpty)

        // 대조군: 요청이 끝나면 쌓인다.
        picker.addNewBook()
        await BookPickerWaiting.settle()

        #expect(picker.path == [.bookAdd])
        #expect(picker.bookAdd?.mode == .addAndStart)
        #expect(harness.model.isBookPickerPresented == true)
    }

    @Test(
        "SEO-209 V12 쌓인 책 추가에서 추가 201 → 고르기 시트 닫힘, 세션 시작 응답 전에 시트가 다 내려감(onDismiss) → 그 뒤 POST /sessions 201(se_n) → 세션 화면 .reading(\"se_n\") 바로 뜸. 대조군: 응답 전에는 세션 화면 없음",
        .timeLimit(.minutes(1))
    )
    func pushedBookAddPresentsSessionWhenPickerAlreadyClosed() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            sessionStartAPI: FakeSessionStartAPI(holdFirst: true, .started(sessionId: "se_n")),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())
        picker.addNewBook()
        let sheet = try #require(picker.bookAdd)
        sheet.title = "[새 책]"

        let adding = Task { await sheet.add() }
        await BookPickerWaiting.until { harness.sessionStartAPI.callCount == 1 }

        #expect(harness.sessionStartAPI.bookIds == ["bk_n"])
        #expect(harness.model.isBookPickerPresented == false)

        // 세션 시작 응답이 오기 전에 고르기 시트가 다 내려간다.
        harness.model.bookPickerDidDismiss()
        // 대조군: 응답 전에는 세션 화면이 없다.
        #expect(harness.presented.routes.isEmpty)

        harness.sessionStartAPI.release()
        await adding.value
        await BookPickerWaiting.settle()

        #expect(harness.presented.routes == [.reading(sessionId: "se_n")])
        #expect(harness.model.isBookPickerPresented == false)
        #expect(harness.model.isBookAddPresented == false)
    }

    @Test(
        "SEO-209 V13 쌓인 책 추가에서 추가 201 뒤 POST /sessions 연결 실패 → 고르기 시트 닫힘, 세션 화면 없음, 서재 startReadingHint \"인터넷에 연결되어 있지 않아요\". 대조군: 세션 시작 201 → startReadingHint nil"
    )
    func pushedBookAddStartFailureShowsOnLibrary() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookPickerPushHarness(
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            sessionStartAPI: FakeSessionStartAPI(.failure(BookPickerFixtures.offline)),
            directory: directory.url
        )
        let picker = try #require(await harness.openPicker())
        picker.addNewBook()
        let sheet = try #require(picker.bookAdd)

        sheet.title = "[새 책]"
        await sheet.add()
        await BookPickerWaiting.until { !harness.model.isBookPickerPresented }
        await BookPickerWaiting.settle()
        harness.model.bookPickerDidDismiss()
        await BookPickerWaiting.settle()

        #expect(harness.sessionStartAPI.bookIds == ["bk_n"])
        #expect(harness.model.isBookPickerPresented == false)
        #expect(harness.presented.routes.isEmpty)
        #expect(harness.model.startReadingHint == "인터넷에 연결되어 있지 않아요")

        // 대조군: 세션 시작이 되면 서재에 문구가 없다.
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookPickerPushHarness(
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            sessionStartAPI: FakeSessionStartAPI(.started(sessionId: "se_n")),
            directory: controlDirectory.url
        )
        let controlPicker = try #require(await control.openPicker())
        controlPicker.addNewBook()
        let controlSheet = try #require(controlPicker.bookAdd)

        controlSheet.title = "[새 책]"
        await controlSheet.add()
        await BookPickerWaiting.until { !control.model.isBookPickerPresented }
        await BookPickerWaiting.settle()
        control.model.bookPickerDidDismiss()
        await BookPickerWaiting.settle()

        #expect(control.presented.routes == [.reading(sessionId: "se_n")])
        #expect(control.model.startReadingHint == nil)
    }
}
