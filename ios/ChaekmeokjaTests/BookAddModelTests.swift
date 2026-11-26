import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookAddModelTests {
    private func makeSheet(_ api: FakeBookAddAPI) -> BookAddModel {
        BookAddModel(
            bookAddAPI: api,
            titleMaxLength: BookAddFixtures.config.bookTitleMaxLength,
            authorMaxLength: BookAddFixtures.config.bookAuthorMaxLength
        )
    }

    @Test("LIB-03 V28 서재의 독서 시작 → 책 추가 시트가 뜬다")
    func startReadingOpensBookAddSheet() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookAddLibraryHarness(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            directory: directory.url
        )
        await harness.model.onAppear()
        #expect(!harness.model.isBookAddPresented)

        harness.model.startReading()

        #expect(harness.model.isBookAddPresented)
        #expect(harness.model.bookAdd != nil)
    }

    @Test(
        "LIB-03 V29 제목 \"  [책 제목]  \", 저자 \"\" → POST /books 본문 title \"[책 제목]\", author 키 없음. 201 → 시트 닫힘, GET /library 1번 더"
    )
    func addTrimsTitleOmitsEmptyAuthorClosesAndReloads() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookAddLibraryHarness(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            directory: directory.url
        )
        let sheet = try #require(await harness.openSheet())
        #expect(harness.libraryAPI.callCount == 1)

        sheet.title = "  [책 제목]  "
        sheet.author = ""
        await sheet.add()

        #expect(harness.bookAddAPI.calls == [BookAddCall(title: "[책 제목]", author: nil)])
        #expect(sheet.didFinish)
        #expect(!harness.model.isBookAddPresented)
        await BookAddWaiting.until { harness.libraryAPI.callCount >= 2 }
        #expect(harness.libraryAPI.callCount == 2)
    }

    @Test(
        "LIB-03 V30 추가 버튼: 제목 \"   \" → 꺼짐 / bookTitleMaxLength 5 → 5자 켜짐, 6자 꺼짐 / 저자 6자 → 꺼짐. 대조군: 한글 5자와 이모지 하나 섞인 5자 → 켜짐(글자 수로 셈)"
    )
    func addButtonFollowsTitleAndAuthorLength() async throws {
        let sheet = makeSheet(FakeBookAddAPI(.success(BookAddFixtures.book)))

        #expect(!sheet.canAdd)

        sheet.title = "   "
        #expect(!sheet.canAdd)

        sheet.title = "가나다라마"
        #expect(sheet.canAdd)

        sheet.title = "가나다라마바"
        #expect(!sheet.canAdd)

        sheet.title = "가나다라마"
        sheet.author = "가나다라마바"
        #expect(!sheet.canAdd)

        sheet.author = "가나다라마"
        #expect(sheet.canAdd)

        // 대조군: 이모지 하나가 섞인 5자(UTF-16으로는 6)
        sheet.author = ""
        sheet.title = "가나다라😀"
        #expect(sheet.canAdd)

        sheet.author = "가나다라😀"
        #expect(sheet.canAdd)
    }

    @Test(
        "LIB-03 V31 409 BOOK_DUPLICATE → \"이미 서재에 있는 책이에요\", 시트 그대로, 추가 꺼짐. 제목 한 글자 고침 → 문구 없음, 추가 켜짐"
    )
    func duplicateShowsMessageUntilTitleChanges() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookAddLibraryHarness(
            bookAddAPI: FakeBookAddAPI(.failure(BookAddFixtures.duplicate)),
            directory: directory.url
        )
        let sheet = try #require(await harness.openSheet())

        sheet.title = "데미안"
        await sheet.add()

        #expect(sheet.message == "이미 서재에 있는 책이에요")
        #expect(!sheet.didFinish)
        #expect(harness.model.isBookAddPresented)
        #expect(!sheet.canAdd)

        sheet.title = "데미얀"

        #expect(sheet.message == nil)
        #expect(sheet.canAdd)
    }

    @Test(
        "LIB-03 V32 응답이 오기 전 추가를 두 번 누름 → POST /books 1번. 대조군: 첫 응답 409 뒤 제목을 고쳐 다시 누름 → POST /books 합 2번 / 첫 응답 연결 실패 뒤 그대로 다시 누름 → 합 2번"
    )
    func addSendsOnceWhileRequestIsInFlight() async throws {
        // 응답 전 두 번 누름
        let held = FakeBookAddAPI(holdFirst: true, .success(BookAddFixtures.book))
        let sheet = makeSheet(held)
        sheet.title = "데미안"

        let first = Task { await sheet.add() }
        await BookAddWaiting.until { held.callCount >= 1 }
        #expect(held.callCount == 1)
        #expect(!sheet.canAdd)

        await sheet.add()
        #expect(held.callCount == 1)

        held.release()
        await first.value
        #expect(held.callCount == 1)

        // 대조군: 409 뒤 제목을 고쳐 다시
        let duplicate = FakeBookAddAPI(.failure(BookAddFixtures.duplicate), .success(BookAddFixtures.book))
        let duplicateSheet = makeSheet(duplicate)
        duplicateSheet.title = "데미안"
        await duplicateSheet.add()
        duplicateSheet.title = "데미얀"
        await duplicateSheet.add()

        #expect(duplicate.callCount == 2)

        // 대조군: 연결 실패 뒤 그대로 다시
        let offline = FakeBookAddAPI(.failure(BookAddFixtures.offline), .success(BookAddFixtures.book))
        let offlineSheet = makeSheet(offline)
        offlineSheet.title = "데미안"
        await offlineSheet.add()
        await offlineSheet.add()

        #expect(offline.callCount == 2)
    }

    @Test("LIB-03 V33 422 → 입력한 내용을 확인해 주세요가 보임 / 연결 실패 → \"인터넷에 연결되어 있지 않아요\". 둘 다 시트 그대로")
    func validationAndOfflineShowMessageAndKeepSheet() async throws {
        // 422
        let validationDirectory = TestDirectory()
        defer { validationDirectory.tearDown() }
        let validation = BookAddLibraryHarness(
            bookAddAPI: FakeBookAddAPI(.failure(BookAddFixtures.validation)),
            directory: validationDirectory.url
        )
        let validationSheet = try #require(await validation.openSheet())
        validationSheet.title = "데미안"
        await validationSheet.add()

        #expect(validationSheet.message == "입력한 내용을 확인해 주세요")
        #expect(!validationSheet.didFinish)
        #expect(validation.model.isBookAddPresented)

        // 연결 실패
        let offlineDirectory = TestDirectory()
        defer { offlineDirectory.tearDown() }
        let offline = BookAddLibraryHarness(
            bookAddAPI: FakeBookAddAPI(.failure(BookAddFixtures.offline)),
            directory: offlineDirectory.url
        )
        let offlineSheet = try #require(await offline.openSheet())
        offlineSheet.title = "데미안"
        await offlineSheet.add()

        #expect(offlineSheet.message == "인터넷에 연결되어 있지 않아요")
        #expect(!offlineSheet.didFinish)
        #expect(offline.model.isBookAddPresented)
    }
}
