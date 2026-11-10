import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct MySentenceCardTests {
    private typealias Fixtures = MySentencesFixtures

    @Test("IOS-21 V10 footerText는 출처와 상대 날짜, 쪽 없음은 제목만, 책 없음은 날짜만")
    func footerTextJoinsSourceAndSavedDay() async throws {
        let savedAt = Fixtures.date("2026-11-05T12:00:00+09:00")
        let items = [
            Highlight(id: "hl_3", text: "작은 습관이 큰 차이를 만든다", page: 132, savedAt: savedAt, book: Fixtures.bookA),
            Highlight(id: "hl_2", text: "쪽수가 없는 문장", page: nil, savedAt: savedAt, book: Fixtures.bookA),
            Highlight(id: "hl_1", text: "책이 없는 문장", page: 7, savedAt: savedAt, book: nil),
        ]
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(Fixtures.page(items)))
        )

        await harness.model.onAppear()

        let rows = harness.model.rows
        try #require(rows.count == 3)
        #expect(rows.map(\.id) == ["hl_3", "hl_2", "hl_1"])

        #expect(rows[0].source == "아주 작은 습관의 힘, 132쪽")
        #expect(rows[0].footerText == "아주 작은 습관의 힘, 132쪽, 3일 전")

        // page null → 제목만
        #expect(rows[1].source == "아주 작은 습관의 힘")
        #expect(rows[1].footerText == "아주 작은 습관의 힘, 3일 전")

        // book null → 날짜만
        #expect(rows[2].source == nil)
        #expect(rows[2].footerText == "3일 전")
    }

    @Test("IOS-21 V11 카드가 쓰는 text와 footerText가 첫 쪽 뒤 다음 쪽까지 이어진다")
    func cardValuesContinueAcrossPages() async throws {
        let firstPage = Fixtures.highlights(from: 1, count: 20)
        let secondPage = Fixtures.highlights(from: 21, count: 5)
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(Fixtures.page(firstPage, nextCursor: "c1")),
                .success(Fixtures.page(secondPage, nextCursor: nil))
            )
        )

        await harness.model.onAppear()

        try #require(harness.model.rows.count == 20)
        #expect(harness.model.rows.map(\.text) == firstPage.map(\.text))
        #expect(harness.model.rows[0].footerText == "아주 작은 습관의 힘, 1쪽, 오늘")
        #expect(harness.model.rows[19].footerText == "아주 작은 습관의 힘, 20쪽, 오늘")

        let lastID = try #require(harness.model.rows.last?.id)
        await harness.model.rowDidAppear(id: lastID)

        #expect(harness.highlightsAPI.calls.map(\.cursor) == [nil, "c1"])
        let rows = harness.model.rows
        try #require(rows.count == 25)
        #expect(rows.map(\.id) == (firstPage + secondPage).map(\.id))
        #expect(rows.map(\.text) == (firstPage + secondPage).map(\.text))
        #expect(rows.map(\.footerText) == (1...25).map { "아주 작은 습관의 힘, \($0)쪽, 오늘" })
    }

    @Test("IOS-19 V16 서재 소스에 \"다시 보기\" 0번, 내 문장 소스에 \"“\" 리터럴 0번")
    func sourcesHaveNoRemovedLabels() throws {
        let libraryFiles = try Self.swiftFiles(in: "Chaekmeokja/Features/Library")
        #expect(!libraryFiles.isEmpty, "서재 소스 파일을 찾지 못했다")
        let mySentencesFiles = try Self.swiftFiles(in: "Chaekmeokja/Features/MySentences")
        #expect(!mySentencesFiles.isEmpty, "내 문장 소스 파일을 찾지 못했다")

        // git grep '"다시 보기"'와 같은 셈: 소스 글자 그대로 찾는다.
        let reviewAgain = "\"다시 보기\""
        let leftQuote = "\"\u{201C}\""

        // 대조군: 같은 셈이 표본에서는 하나씩 잡는다.
        #expect(Self.count(of: reviewAgain, in: "Text(\(reviewAgain))") == 1)
        #expect(Self.count(of: leftQuote, in: "Text(\(leftQuote))") == 1)

        var libraryOffenders: [String] = []
        for file in libraryFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            if Self.count(of: reviewAgain, in: source) > 0 {
                libraryOffenders.append(file.lastPathComponent)
            }
        }
        #expect(libraryOffenders.isEmpty, "\"다시 보기\"가 있는 파일: \(libraryOffenders)")

        var mySentencesOffenders: [String] = []
        for file in mySentencesFiles {
            let source = try String(contentsOf: file, encoding: .utf8)
            if Self.count(of: leftQuote, in: source) > 0 {
                mySentencesOffenders.append(file.lastPathComponent)
            }
        }
        #expect(mySentencesOffenders.isEmpty, "왼쪽 큰따옴표 리터럴이 있는 파일: \(mySentencesOffenders)")
    }

    // MARK: - 소스 읽기

    /// `ios/` 아래 `folder`의 `.swift` 파일(아래 폴더 포함).
    private static func swiftFiles(in folder: String) throws -> [URL] {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
