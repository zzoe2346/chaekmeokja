import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 읽는 책이 없는 서재의 첫 책 카드(LIB-08, `2026-11-19-ios-library-first-book`). 화면 모델로 본다.
@Suite
@MainActor
struct LibraryFirstBookTests {
    private typealias Fixtures = FirstBookFixtures

    @Test(
        """
        LIB-08 V1 readingBookTotal 0, finishedBookCount 0 → showsFirstBookCard true, .first, "첫 책을 골라 볼까요?" \
        / finishedBookCount 2 → .next, "다음 책을 골라 볼까요?". 대조군: readingBookTotal 1 → showsFirstBookCard false
        """
    )
    func cardShowsWhenNoReadingBook() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }

        let first = LibraryHarness(libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)), directory: directory.url)
        await first.model.onAppear()

        #expect(first.model.showsFirstBookCard == true)
        let firstCard = try #require(first.model.firstBookCard)
        #expect(firstCard.kind == .first)
        #expect(firstCard.title == "첫 책을 골라 볼까요?")
        #expect(firstCard.message == "지금 읽는 책 제목을 적으면 바로 독서를 시작해요")

        let nextDirectory = TestDirectory()
        defer { nextDirectory.tearDown() }
        let next = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.onlyFinished)), directory: nextDirectory.url)
        await next.model.onAppear()

        #expect(next.model.showsFirstBookCard == true)
        let nextCard = try #require(next.model.firstBookCard)
        #expect(nextCard.kind == .next)
        #expect(nextCard.title == "다음 책을 골라 볼까요?")
        #expect(nextCard.message == "다음에 읽을 책 제목을 적으면 바로 독서를 시작해요")

        // 대조군: 읽는 책 1권
        let readingDirectory = TestDirectory()
        defer { readingDirectory.tearDown() }
        let reading = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.afterAdd())), directory: readingDirectory.url)
        await reading.model.onAppear()

        #expect(reading.model.phase == .loaded)
        #expect(reading.model.showsFirstBookCard == false)
    }

    @Test(
        """
        LIB-08 V2 불러오는 중(.loading), 불러오지 못함(.failed) → showsFirstBookCard false. \
        대조군: 연결 실패 + 캐시(readingBookTotal 0) → true
        """
    )
    func cardHiddenWhileLoadingOrFailed() async throws {
        // 불러오는 중
        let loadingDirectory = TestDirectory()
        defer { loadingDirectory.tearDown() }
        let held = FakeLibraryAPI(holdFirst: true, .success(Fixtures.noBooks))
        let loading = LibraryHarness(libraryAPI: held, directory: loadingDirectory.url)
        let appearing = Task { await loading.model.onAppear() }
        await loading.waitForFirstCall()

        #expect(loading.model.phase == .loading)
        #expect(loading.model.showsFirstBookCard == false)

        held.release()
        await appearing.value

        // 불러오지 못함(캐시 없음)
        let failedDirectory = TestDirectory()
        defer { failedDirectory.tearDown() }
        let failed = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.serverError)), directory: failedDirectory.url)
        await failed.model.onAppear()

        #expect(failed.model.phase == .failed)
        #expect(failed.model.showsFirstBookCard == false)

        // 대조군: 연결 실패 + 캐시
        let cachedDirectory = TestDirectory()
        defer { cachedDirectory.tearDown() }
        LibraryCache(directory: cachedDirectory.url).save(Fixtures.noBooks, userID: LibraryFixtures.userA)
        let cached = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)), directory: cachedDirectory.url)
        await cached.model.onAppear()

        #expect(cached.model.phase == .loaded)
        #expect(cached.model.isOffline == true)
        #expect(cached.model.showsFirstBookCard == true)
    }

    @Test(
        "LIB-08 V3 readingBookTotal 0, finishedBookCount 2, todayReview 있음 → sections = [오늘의 문장, 빈 서재, 다 읽은 책]"
    )
    func sectionsStayTheSame() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.finishedWithTodayReview)), directory: directory.url)
        await harness.model.onAppear()

        #expect(harness.model.sections == [.todayReview, .emptyLibrary, .finished])
        #expect(harness.model.showsFirstBookCard == true)
    }

    @Test(
        """
        LIB-08 V4 카드가 보임, 제목 "" → startButtonTitle "추가하고 독서 시작", canTapStartButton false \
        / "  " → false / "[책 제목]" → true. 대조군: readingBookTotal 1 → "독서 시작", canTapStartButton == canStartReading
        """
    )
    func startButtonFollowsCardTitle() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = ""
        #expect(harness.model.startButtonTitle == "추가하고 독서 시작")
        #expect(harness.model.canTapStartButton == false)

        harness.model.firstBook.title = "  "
        #expect(harness.model.canTapStartButton == false)

        harness.model.firstBook.title = "[책 제목]"
        #expect(harness.model.canTapStartButton == true)

        // 대조군: 읽는 책 1권
        let readingDirectory = TestDirectory()
        defer { readingDirectory.tearDown() }
        let reading = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.afterAdd())),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: readingDirectory.url
        )
        await reading.model.onAppear()

        #expect(reading.model.showsFirstBookCard == false)
        #expect(reading.model.startButtonTitle == "독서 시작")
        #expect(reading.model.canTapStartButton == reading.model.canStartReading)
        #expect(reading.model.canStartReading == true)
    }

    @Test(
        """
        LIB-08 V5 카드가 보임, 제목 "  [책 제목]  " → tapStartButton() → POST /books 1번(title "[책 제목]", author 없음), \
        POST /sessions 1번(그 책), .reading 1번, GET /library 1번 더. 대조군: 두 시트 안 뜸 \
        / finishedBookCount 2(.next) → 같은 결과, 다 읽은 책 칸 그대로
        """
    )
    func tapStartButtonAddsAndStarts() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks), .success(Fixtures.afterAdd())),
            bookAddAPI: bookAddAPI,
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = "  [책 제목]  "
        await harness.model.tapStartButton()
        await BookPickerWaiting.until { harness.libraryAPI.callCount == 2 && !harness.presented.routes.isEmpty }
        await BookPickerWaiting.settle()

        #expect(bookAddAPI.calls == [BookAddCall(title: "[책 제목]", author: nil)])
        #expect(harness.sessionStartAPI.bookIds == ["bk_n"])
        #expect(harness.presented.routes == [.reading(sessionId: "se_n")])
        #expect(harness.libraryAPI.callCount == 2)
        #expect(harness.model.isBookPickerPresented == false)
        #expect(harness.model.isBookAddPresented == false)

        // 다 읽은 책만 있는 서재
        let nextDirectory = TestDirectory()
        defer { nextDirectory.tearDown() }
        let nextBookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let next = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(
                .success(Fixtures.onlyFinished), .success(Fixtures.afterAdd(finishedBookCount: 2))),
            bookAddAPI: nextBookAddAPI,
            directory: nextDirectory.url
        )
        await next.model.onAppear()
        let card = try #require(next.model.firstBookCard)
        #expect(card.kind == .next)
        #expect(next.model.sections.contains(.finished))

        next.model.firstBook.title = "[책 제목]"
        await next.model.tapStartButton()
        await BookPickerWaiting.until { next.libraryAPI.callCount == 2 && !next.presented.routes.isEmpty }
        await BookPickerWaiting.settle()

        #expect(nextBookAddAPI.calls == [BookAddCall(title: "[책 제목]", author: nil)])
        #expect(next.sessionStartAPI.bookIds == ["bk_n"])
        #expect(next.presented.routes == [.reading(sessionId: "se_n")])
        #expect(next.libraryAPI.callCount == 2)
        #expect(next.model.isBookPickerPresented == false)
        #expect(next.model.isBookAddPresented == false)
        #expect(next.model.sections.contains(.finished))
    }

    @Test(
        """
        LIB-08 V6 카드가 보임, 응답 전에 tapStartButton() 두 번 → POST /books 1번, POST /sessions 1번. \
        대조군: 첫 응답 연결 실패 뒤 다시 → POST /books 합 2번, 그 사이 firstBook.message "인터넷에 연결되어 있지 않아요"
        """
    )
    func doubleTapAddsOnce() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let held = FakeBookAddAPI(holdFirst: true, .success(StartModeFixtures.newBook))
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks), .success(Fixtures.afterAdd())),
            bookAddAPI: held,
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = "[책 제목]"
        let first = Task { await harness.model.tapStartButton() }
        await BookPickerWaiting.until { held.callCount == 1 }
        await harness.model.tapStartButton()
        held.release()
        await first.value
        await BookPickerWaiting.until { harness.sessionStartAPI.callCount >= 1 }
        await BookPickerWaiting.settle()

        #expect(held.callCount == 1)
        #expect(harness.sessionStartAPI.callCount == 1)

        // 대조군: 연결 실패 뒤 다시
        let retryDirectory = TestDirectory()
        defer { retryDirectory.tearDown() }
        let retryAPI = FakeBookAddAPI(.failure(BookAddFixtures.offline), .success(StartModeFixtures.newBook))
        let retry = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks), .success(Fixtures.afterAdd())),
            bookAddAPI: retryAPI,
            directory: retryDirectory.url
        )
        await retry.model.onAppear()
        retry.model.firstBook.title = "[책 제목]"

        await retry.model.tapStartButton()
        #expect(retryAPI.callCount == 1)
        #expect(retry.model.firstBook.message == "인터넷에 연결되어 있지 않아요")

        await retry.model.tapStartButton()
        await BookPickerWaiting.until { retry.sessionStartAPI.callCount >= 1 }
        await BookPickerWaiting.settle()

        #expect(retryAPI.callCount == 2)
        #expect(retry.sessionStartAPI.callCount == 1)
    }

    @Test(
        """
        LIB-08 V7 409 BOOK_DUPLICATE(bk_9) → "이미 서재에 있는 책이에요", canTapStartButton false, 그 책으로 독서 시작 → \
        POST /sessions bk_9 / 422 → "입력한 내용을 확인해 주세요", POST /sessions 0번 \
        / 201 뒤 POST /sessions 연결 실패 → startReadingHint "인터넷에 연결되어 있지 않아요", GET /library 1번 더
        """
    )
    func rejectionsShowUnderTitle() async throws {
        // 409, 그 책 ID를 앎
        let duplicateDirectory = TestDirectory()
        defer { duplicateDirectory.tearDown() }
        let duplicate = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeThrowingBookAddAPI(Fixtures.duplicateBk9),
            directory: duplicateDirectory.url
        )
        await duplicate.model.onAppear()
        try #require(duplicate.model.showsFirstBookCard)
        duplicate.model.firstBook.title = "[책 제목]"
        await duplicate.model.tapStartButton()

        #expect(duplicate.model.firstBook.message == "이미 서재에 있는 책이에요")
        #expect(duplicate.model.canTapStartButton == false)
        #expect(duplicate.model.firstBook.showsStartDuplicate == true)
        #expect(duplicate.sessionStartAPI.callCount == 0)

        await duplicate.model.firstBook.startDuplicate()
        await BookPickerWaiting.until { duplicate.sessionStartAPI.callCount >= 1 }
        await BookPickerWaiting.settle()

        #expect(duplicate.sessionStartAPI.bookIds == ["bk_9"])

        // 422
        let rejectedDirectory = TestDirectory()
        defer { rejectedDirectory.tearDown() }
        let rejected = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeThrowingBookAddAPI(Fixtures.titleTooLong),
            directory: rejectedDirectory.url
        )
        await rejected.model.onAppear()
        rejected.model.firstBook.title = "[책 제목]"
        await rejected.model.tapStartButton()
        await BookPickerWaiting.settle()

        #expect(rejected.model.firstBook.message == "입력한 내용을 확인해 주세요")
        #expect(rejected.sessionStartAPI.callCount == 0)

        // 201 뒤 세션 시작 연결 실패
        let failedDirectory = TestDirectory()
        defer { failedDirectory.tearDown() }
        let failed = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks), .success(Fixtures.afterAdd())),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            sessionStartAPI: FakeSessionStartAPI(.failure(Fixtures.sessionOffline)),
            directory: failedDirectory.url
        )
        await failed.model.onAppear()
        failed.model.firstBook.title = "[책 제목]"
        await failed.model.tapStartButton()
        await BookPickerWaiting.until { failed.libraryAPI.callCount == 2 }
        await BookPickerWaiting.settle()

        #expect(failed.sessionStartAPI.bookIds == ["bk_n"])
        #expect(failed.model.startReadingHint == "인터넷에 연결되어 있지 않아요")
        #expect(failed.libraryAPI.callCount == 2)
        #expect(failed.presented.routes.isEmpty)
    }

    @Test(
        """
        LIB-08 V8 bookTitleMaxLength 5 → 제목 5자 canTapStartButton true / 6자 false. \
        대조군: 연결 실패 + 캐시로 카드가 보임, 제목 "[책 제목]" → false, startReadingHint "연결되면 독서를 시작할 수 있어요"
        """
    )
    func startButtonFollowsLengthAndConnection() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            bookTitleMaxLength: 5,
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = "다섯글자요"
        #expect(harness.model.canTapStartButton == true)

        harness.model.firstBook.title = "여섯글자예요"
        #expect(harness.model.canTapStartButton == false)

        // 대조군: 연결 실패 + 캐시
        let cachedDirectory = TestDirectory()
        defer { cachedDirectory.tearDown() }
        LibraryCache(directory: cachedDirectory.url).save(Fixtures.noBooks, userID: LibraryFixtures.userA)
        let cached = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: cachedDirectory.url
        )
        await cached.model.onAppear()
        try #require(cached.model.showsFirstBookCard)

        cached.model.firstBook.title = "[책 제목]"
        #expect(cached.model.canTapStartButton == false)
        #expect(cached.model.startReadingHint == "연결되면 독서를 시작할 수 있어요")
    }

    @Test(
        """
        LIB-08 V10 카드가 보이는 동안 startReading()을 직접 부름 → 책 추가 시트(finishedBookCount 0) \
        / 책 고르기 시트(finishedBookCount 1)
        """
    )
    func startReadingKeepsSheets() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let noBooks = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: directory.url
        )
        await noBooks.model.onAppear()
        try #require(noBooks.model.showsFirstBookCard)

        noBooks.model.startReading()

        #expect(noBooks.model.isBookAddPresented == true)
        #expect(noBooks.model.isBookPickerPresented == false)

        let finishedDirectory = TestDirectory()
        defer { finishedDirectory.tearDown() }
        let finished = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty(readingBookTotal: 0, finishedBookCount: 1))),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: finishedDirectory.url
        )
        await finished.model.onAppear()
        try #require(finished.model.showsFirstBookCard)

        finished.model.startReading()

        #expect(finished.model.isBookPickerPresented == true)
        #expect(finished.model.isBookAddPresented == false)
    }

    @Test("LIB-08 V11 201 뒤 → firstBook.title \"\" (새 입력 모델). 대조군: 409 뒤 → 제목 그대로")
    func titleClearsOnlyAfterAdd() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let added = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks), .success(Fixtures.afterAdd())),
            bookAddAPI: FakeBookAddAPI(.success(StartModeFixtures.newBook)),
            directory: directory.url
        )
        await added.model.onAppear()
        added.model.firstBook.title = "[책 제목]"
        await added.model.tapStartButton()
        await BookPickerWaiting.until { added.libraryAPI.callCount == 2 }
        await BookPickerWaiting.settle()

        #expect(added.model.firstBook.title == "")

        // 대조군: 409
        let duplicateDirectory = TestDirectory()
        defer { duplicateDirectory.tearDown() }
        let duplicate = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.noBooks)),
            bookAddAPI: FakeThrowingBookAddAPI(Fixtures.duplicateBk9),
            directory: duplicateDirectory.url
        )
        await duplicate.model.onAppear()
        duplicate.model.firstBook.title = "[책 제목]"
        await duplicate.model.tapStartButton()
        await BookPickerWaiting.settle()

        #expect(duplicate.model.firstBook.message == "이미 서재에 있는 책이에요")
        #expect(duplicate.model.firstBook.title == "[책 제목]")
    }
}
