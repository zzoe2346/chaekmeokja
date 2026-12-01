import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재 소제목이 모두 카드 밖 `DSSectionHeader`이고, 다 읽은 책 펼침 줄이 "N권 보기"/"접기"인지(SEO-252).
/// 글자는 화면 모델 값으로, 어느 칸이 부품을 쓰는지는 `LibraryView.swift` 소스(주석 뺌)로 본다.
@Suite
@MainActor
struct LibrarySectionHeaderTests {
    @Test(
        """
        SEO-252 V7 LibraryModel.sectionHeader → pending "이어서 하기", todayReview "오늘의 문장", \
        reading "읽고 있는 책", recentHighlights "최근 문장", finished "다 읽은 책". 대조군: emptyLibrary nil
        """
    )
    func sectionHeaderTexts() {
        #expect(LibraryModel.sectionHeader(.pending) == "이어서 하기")
        #expect(LibraryModel.sectionHeader(.todayReview) == "오늘의 문장")
        #expect(LibraryModel.sectionHeader(.reading) == "읽고 있는 책")
        #expect(LibraryModel.sectionHeader(.recentHighlights) == "최근 문장")
        #expect(LibraryModel.sectionHeader(.finished) == "다 읽은 책")

        // 대조군: 첫 책 카드 칸은 소제목이 없다.
        #expect(LibraryModel.sectionHeader(.emptyLibrary) == nil)
    }

    @Test(
        """
        SEO-252 V8 LibraryView 다섯 칸(pending·today·reading·recent·finished) → 칸마다 DSSectionHeader( 1번 이상, \
        옛 소제목 모양 0개, TodaySentenceCard( 식에 title: 없음. 대조군: 같은 셈이 지금 서재 모양에서 옛 소제목을 찾음
        """
    )
    func librarySectionsUseSectionHeader() throws {
        let code = try SectionHeaderSource.code(Self.library)
        for section in ["pendingSection", "todaySection", "readingSection", "recentSection", "finishedSection"] {
            let body = try SectionHeaderSource.body(after: "private var \(section): some View", in: code)
            #expect(DSSource.callCount(of: "DSSectionHeader", in: body) >= 1, "\(section)")
        }
        #expect(SectionHeaderSource.oldHeaderCount(in: code) == 0)

        let cards = MovedCopy.calls(named: "TodaySentenceCard", in: code)
        #expect(cards.count == 1)
        #expect(cards.allSatisfy { !$0.contains("title:") }, "\(cards)")

        // 대조군: 카드 밖 회색 글자, 카드 안 녹색 작은 글자, 헤더 안 Text를 모두 센다.
        let old = """
            Section(String(localized: .libraryRecentHeader)) { rows }
            Section { rows } header: {
                Text(.libraryReadingHeader)
            }
            Text(title)
                .dsTextStyle(.sectionTitle)
                .foregroundStyle(DSColor.brand)
            """
        #expect(SectionHeaderSource.oldHeaderCount(in: old) == 3)
        #expect(SectionHeaderSource.oldHeaderCount(in: "Section { rows } header: { DSSectionHeader(title) }") == 0)
        let oldCard = "TodaySentenceCard(\n    title: card.title,\n    text: card.text\n) { open() }"
        #expect(MovedCopy.calls(named: "TodaySentenceCard", in: oldCard).allSatisfy { $0.contains("title:") })
    }

    @Test(
        """
        SEO-252 V10 다 읽은 책 3권 → 펼침 줄 "3권 보기" / 펼치면 "접기" / 접으면 "3권 보기". \
        대조군: 5권이면 "5권 보기"
        """
    )
    func finishedToggleText() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1), readingBookTotal: 1, finishedBookCount: 3),
            booksAPI: FakeBookListAPI(finished: [
                BookPage(items: BookListFixtures.books(from: 101, count: 3), nextCursor: nil)
            ]),
            directory: directory.url
        )
        await harness.model.onAppear()
        let model = harness.model

        #expect(model.isFinishedExpanded == false)
        #expect(model.finishedToggleText == "3권 보기")

        await model.expandFinishedBooks()
        #expect(model.isFinishedExpanded == true)
        #expect(model.finishedToggleText == "접기")

        model.collapseFinishedBooks()
        #expect(model.isFinishedExpanded == false)
        #expect(model.finishedToggleText == "3권 보기")

        // 대조군: 개수를 따라간다.
        let fiveDirectory = TestDirectory()
        defer { fiveDirectory.tearDown() }
        let five = BookListHarness(
            library: BookListFixtures.library(
                readingBooks: BookListFixtures.books(from: 1, count: 1), readingBookTotal: 1, finishedBookCount: 5),
            booksAPI: FakeBookListAPI(),
            directory: fiveDirectory.url
        )
        await five.model.onAppear()
        #expect(five.model.finishedToggleText == "5권 보기")
    }

    @Test(
        """
        SEO-252 V11 LibraryView 다 읽은 책 칸 → DSDisclosureRow( 식 1개이고 그 이름이 model.finishedToggleText. \
        대조군: 같은 읽기가 옛 줄(finishedTitleText, count:)에서는 finishedToggleText를 찾지 않음
        """
    )
    func finishedRowUsesToggleText() throws {
        let code = try SectionHeaderSource.code(Self.library)
        let body = try SectionHeaderSource.body(after: "private var finishedSection: some View", in: code)
        let rows = MovedCopy.calls(named: "DSDisclosureRow", in: body)
        #expect(rows.count == 1)
        #expect(rows.allSatisfy { $0.contains("model.finishedToggleText") }, "\(rows)")

        // 대조군
        let old = """
            DSDisclosureRow(
                model.finishedTitleText,
                count: model.finishedCountText,
                isExpanded: model.isFinishedExpanded
            ) { toggle() }
            """
        let oldRows = MovedCopy.calls(named: "DSDisclosureRow", in: old)
        #expect(oldRows.count == 1)
        #expect(oldRows.allSatisfy { !$0.contains("model.finishedToggleText") })
    }

    private static let library = "Library/LibraryView.swift"
}
