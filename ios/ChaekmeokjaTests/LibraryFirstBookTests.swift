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
        "LIB-08 V3 readingBookTotal 0, finishedBookCount 2, todayReview 있음 → sections = [오늘의 문장], 첫 책 카드 보임"
    )
    func sectionsStayTheSame() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(Fixtures.finishedWithTodayReview)), directory: directory.url)
        await harness.model.onAppear()

        #expect(harness.model.sections == [.todayReview])
        #expect(harness.model.showsFirstBookCard == true)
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

}
