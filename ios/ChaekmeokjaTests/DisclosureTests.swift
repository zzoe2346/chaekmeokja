import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 접고 펴는 곳 한 모양(`2026-11-16-ios-qa13-polish` 09).
/// 섹션 화살표는 머리 오른쪽 ⌄/⌃, 그 자리 목록 펼침은 "N개 더 보기", 펼친 뒤에는 "접기".
/// 펼침 상태와 받은 수는 화면 모델로, 화살표와 문구는 소스로 본다.
@Suite
@MainActor
struct DisclosureTests {
    @Test(
        """
        LIB-01 V9 소스: LibraryView.swift에 DisclosureGroup( 0번, 서재·ActionListView.swift·BookPickerSheet.swift \
        섹션 머리가 펼침 상태로 화살표를 고름("chevron.up" : "chevron.down" 각 1번 이상)
        """
    )
    func sectionHeadersUseSameChevron() throws {
        let library = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(Self.count(of: "DisclosureGroup(", in: library) == 0)

        let chevron = "\"chevron.up\" : \"chevron.down\""
        #expect(Self.count(of: chevron, in: library) >= 1)
        let actionList = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Actions/ActionListView.swift")
        #expect(Self.count(of: chevron, in: actionList) >= 1)
        let bookPicker = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/BookPicker/BookPickerSheet.swift")
        #expect(Self.count(of: chevron, in: bookPicker) >= 1)
    }

    @Test("LIB-01 V9 서재 다 읽은 책 머리 누르기 → 펼침 상태 true, 다시 누르기 → false. 대조군: 누르기 전 false")
    func libraryFinishedHeaderToggles() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1),
                readingBookTotal: 1,
                finishedBookCount: 3
            ),
            booksAPI: FakeBookListAPI(finished: [
                BookPage(items: BookListFixtures.books(from: 101, count: 3), nextCursor: nil)
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()
        #expect(harness.model.isFinishedExpanded == false)

        // 머리 누르기: 펼침
        await harness.model.expandFinishedBooks()

        #expect(harness.model.isFinishedExpanded == true)
        #expect(harness.model.finishedBooks.map(\.id) == BookListFixtures.books(from: 101, count: 3).map(\.id))

        // 다시 누르기: 접힘
        harness.model.collapseFinishedBooks()

        #expect(harness.model.isFinishedExpanded == false)
    }

    @Test(
        """
        LIB-01 V10 readingBooks 20권, readingBookTotal 25 → "5권 더 보기", 누르면 GET /books?status=reading을 \
        nextCursor가 null일 때까지 받고 25권 펼침 / 펼친 뒤 "접기" → 다시 20권만, GET /books 추가 0번, \
        "5권 더 보기" 다시 보임. 대조군: readingBookTotal 20 → 버튼 없음, GET /books 0번
        """
    )
    func readingBooksExpandAndCollapse() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstTwenty = BookListFixtures.books(from: 1, count: 20)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 25),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: Array(firstTwenty.prefix(10)), nextCursor: "r1"),
                BookPage(items: Array(firstTwenty.suffix(10)), nextCursor: "r2"),
                BookPage(items: BookListFixtures.books(from: 21, count: 5), nextCursor: nil),
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.allReadingBooksText == "5권 더 보기")
        #expect(harness.model.showsAllReadingButton == true)
        #expect(harness.model.showsAllReadingBooks == false)
        #expect(harness.model.coverBooks.count == 20)
        #expect(harness.booksAPI.calls.isEmpty)

        // "5권 더 보기": 끝까지 받고 펼침
        await harness.model.showAllReadingBooks()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 3)
        #expect(calls.allSatisfy { $0.status == .reading })
        #expect(calls.map(\.cursor) == [nil, "r1", "r2"])
        #expect(harness.model.showsAllReadingBooks == true)
        #expect(harness.model.coverBooks.map(\.id) == BookListFixtures.books(from: 1, count: 25).map(\.id))

        // "접기": 다시 20권만, 더 부르지 않음
        harness.model.hideAllReadingBooks()

        #expect(harness.model.showsAllReadingBooks == false)
        #expect(harness.model.coverBooks.map(\.id) == firstTwenty.map(\.id))
        #expect(harness.booksAPI.calls.count == 3)
        #expect(harness.model.allReadingBooksText == "5권 더 보기")

        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(Self.count(of: "\"접기\"", in: view) >= 1)

        // 대조군: 받은 수와 전체 수가 같음
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 20),
            booksAPI: FakeBookListAPI(),
            directory: controlDirectory.url
        )

        await control.model.onAppear()

        #expect(control.model.allReadingBooksText == nil)
        #expect(control.model.showsAllReadingButton == false)
        #expect(control.booksAPI.calls.count == 0)
    }

    @Test(
        """
        LIB-04 V11 기록 5개(3개 보임) → "기록 2개 더 보기" / 누르면 5개 / 펼친 뒤 "접기" → ses_1~ses_3 3개, \
        "기록 2개 더 보기" 다시 보임. BookDetailView.swift에 "접기" 1번 이상
        """
    )
    func sessionsExpandAndCollapse() async throws {
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(sessions: BookDetailFixtures.sessions(from: 1, count: 5)))))
        await harness.model.onAppear()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")

        harness.model.showAllSessions()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3", "ses_4", "ses_5"])
        #expect(harness.model.moreSessionsText == nil)

        // "접기"
        harness.model.hideAllSessions()

        #expect(harness.model.showsAllSessions == false)
        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")

        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        #expect(Self.count(of: "\"접기\"", in: view) >= 1)
    }

    @Test(
        """
        REV-14 V12 ReviewView.swift에 "이 페이지의 다른 문장 \\(…)개 더 보기" 1번, "개 보기\\")" 꼴의 "더" 없는 문구 0번, \
        "접기" 1번
        """
    )
    func reviewOtherSentencesUsesMoreAndCollapse() throws {
        let source = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Review/ReviewView.swift")
        let more = try Regex(#""이 페이지의 다른 문장 \\\([^"\n]*\)개 더 보기""#)
        #expect(source.matches(of: more).count == 1)
        #expect(Self.count(of: "개 보기\")", in: source) == 0)
        #expect(Self.count(of: "\"접기\"", in: source) == 1)

        // 대조군: 고르는 식이 옛 문구는 잡지 않고 새 문구만 잡는다.
        #expect("\"이 페이지의 다른 문장 \\(photo.otherSentenceCount)개 보기\"".matches(of: more).count == 0)
        #expect("\"이 페이지의 다른 문장 \\(photo.otherSentenceCount)개 더 보기\"".matches(of: more).count == 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄(앞 공백 뒤 `//`)을 뺀다.
    private static func sourceWithoutComments(at path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
