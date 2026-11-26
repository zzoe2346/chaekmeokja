import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 출처 줄 "책 제목, N쪽"과 오른쪽 날짜 한 형식(`2026-11-16-ios-qa13-polish` 08, 21).
/// 값은 화면 모델로, 배치와 "먹음" 없음은 소스로 본다.
@Suite
@MainActor
struct SourceLineTests {
    @Test(
        """
        MY-03 V4 상세 page 132, savedAt 10월 24일(올해) → 출처 줄 "아주 작은 습관의 힘, 132쪽", 날짜 "10월 24일" \
        / page null → "아주 작은 습관의 힘", "10월 24일" / 작년 → "2025년 12월 31일". \
        대조군: 상세 모델 값과 HighlightDetail 소스 문자열에 "먹음" 0번
        """
    )
    func highlightDetailSplitsSourceAndDate() async throws {
        let withPage = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(HighlightDetailFixtures.detail(page: 132))))
        await withPage.model.onAppear()
        #expect(withPage.model.phase == .loaded)
        #expect(withPage.model.sourceLine == "아주 작은 습관의 힘, 132쪽")
        #expect(withPage.model.dateLine == "10월 24일")

        let noPage = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(HighlightDetailFixtures.detail(page: nil))))
        await noPage.model.onAppear()
        #expect(noPage.model.sourceLine == "아주 작은 습관의 힘")
        #expect(noPage.model.dateLine == "10월 24일")

        // 2025-12-31 12:00(Asia/Seoul), 고정 시계는 2026년.
        let lastYear = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(
                detail: .success(
                    HighlightDetailFixtures.detail(
                        page: 132, savedAt: MySentencesFixtures.date("2025-12-31T03:00:00Z")))))
        await lastYear.model.onAppear()
        #expect(lastYear.model.sourceLine == "아주 작은 습관의 힘, 132쪽")
        #expect(lastYear.model.dateLine == "2025년 12월 31일")

        // 대조군: 모델이 내는 값과 소스 문자열 어디에도 "먹음"이 없다.
        let outputs = [withPage.model, noPage.model, lastYear.model].flatMap { [$0.sourceLine, $0.dateLine] }
        #expect(outputs.allSatisfy { $0 != nil })
        #expect(outputs.compactMap { $0 }.filter { $0.contains("먹음") } == [])
        try Self.expectNoEaten(
            in: [
                "Chaekmeokja/Features/HighlightDetail/HighlightDetailModel.swift",
                "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift",
            ])
    }

    @Test(
        """
        IOS-22 V5 복습 카드 문장 page 132, 같은 날 → 출처 "[책 제목], 132쪽", 날짜 "오늘" / 하루 전 → "어제" \
        / 3일 전 → "3일 전" / 2025-12-31 → "2025년 12월 31일". 대조군: 카드 모델 값과 ReviewCard 소스 문자열에 "먹음" 0번
        """
    )
    func reviewCardSplitsSourceAndRelativeDay() async throws {
        // 고정 시계 2026-11-08 10:00(Asia/Seoul).
        let cases: [(savedAt: String, day: String)] = [
            ("2026-11-08T08:00:00+09:00", "오늘"),
            ("2026-11-07T10:00:00+09:00", "어제"),
            ("2026-11-05T10:00:00+09:00", "3일 전"),
            ("2025-12-31T12:00:00+09:00", "2025년 12월 31일"),
        ]
        var outputs: [String?] = []
        for (savedAt, day) in cases {
            let harness = ReviewCardHarness(
                api: ReviewCardDetailAPI(
                    detail: [
                        .success(ReviewCardFixtures.detail(page: 132, savedAt: ReviewCardFixtures.date(savedAt)))
                    ]))

            await harness.model.load()

            #expect(harness.model.phase == .loaded)
            #expect(harness.model.sourceLine == "[책 제목], 132쪽")
            #expect(harness.model.eatenLine == day)
            outputs += [harness.model.sourceLine, harness.model.eatenLine]
        }

        // 대조군: 모델이 내는 값과 소스 문자열 어디에도 "먹음"이 없다.
        #expect(outputs.count == 8)
        #expect(outputs.allSatisfy { $0 != nil })
        #expect(outputs.compactMap { $0 }.filter { $0.contains("먹음") } == [])
        try Self.expectNoEaten(
            in: [
                "Chaekmeokja/Features/ReviewCard/ReviewCardModel.swift",
                "Chaekmeokja/Features/ReviewCard/ReviewCardView.swift",
            ])
    }

    @Test(
        """
        MY-01 V6 S12 줄 page 1, 오늘 → 출처 sourceText "아주 작은 습관의 힘, 1쪽", 날짜 dateText "오늘" 두 값 \
        (화면이 한 문자열 footerText로 그리지 않음) / 소스: 두 값이 같은 HStack에 있고 사이에 Spacer, 날짜가 오른쪽. \
        대조군: page null → 출처 "아주 작은 습관의 힘"
        """
    )
    func mySentenceRowSplitsSourceAndDate() async throws {
        let items = [
            Highlight(
                id: "hl_2", text: "작은 습관이 큰 차이를 만든다", page: 1,
                savedAt: MySentencesFixtures.date("2026-11-08T09:00:00+09:00"), book: MySentencesFixtures.bookA),
            Highlight(
                id: "hl_1", text: "쪽수가 없는 문장", page: nil,
                savedAt: MySentencesFixtures.date("2026-11-08T08:00:00+09:00"), book: MySentencesFixtures.bookA),
        ]
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(.success(MySentencesFixtures.page(items))))

        await harness.model.onAppear()

        let rows = harness.model.rows
        try #require(rows.count == 2)
        #expect(rows[0].id == "hl_2")
        #expect(rows[0].sourceText == "아주 작은 습관의 힘, 1쪽")
        #expect(rows[0].dateText == "오늘")

        // 대조군: page null → 제목만, 날짜는 따로.
        #expect(rows[1].sourceText == "아주 작은 습관의 힘")
        #expect(rows[1].dateText == "오늘")

        // 소스: 내 문장 화면 파일들이 출처·날짜를 한 문자열(footerText)로 그리지 않고,
        // 한 HStack 안에 출처 → Spacer → 날짜 차례로 둔다.
        let scans = try Self.swiftFiles(in: "Chaekmeokja/Features/MySentences")
            .map { SourceLineScan(try Self.sourceWithoutComments(at: $0)) }
        #expect(scans.map { $0.codeCount(of: ".footerText") }.reduce(0, +) == 0)

        // 카드는 DS SentenceCard의 목록 모양(listCard)이 그린다(SEO-172). 화면은 출처와 날짜를 따로 넘기고,
        // listCard 안 HStack이 출처 → Spacer → 날짜 차례로 둔다.
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/MySentences/MySentencesView.swift")
        let passes =
            #"(?<![A-Za-z])SentenceCard\([^)]*source: row\.sourceText,[^)]*timeText: row\.dateText,[^)]*placement: \.list"#
        #expect(view.range(of: passes, options: .regularExpression) != nil)
        let sentenceCard = SourceLineScan(
            try Self.sourceWithoutComments(
                at: "Packages/DesignSystem/Sources/DesignSystem/Components/SentenceCard.swift"))
        let listCards = sentenceCard.blocks(after: "func listCard(").map(SourceLineScan.init)
        let rowStacks = listCards.flatMap { $0.blocks(after: "HStack") }.filter { block in
            guard let source = block.range(of: "parts.source"),
                let spacer = block.range(of: "Spacer(", range: source.upperBound..<block.endIndex)
            else { return false }
            return block.range(of: "parts.timeText", range: spacer.upperBound..<block.endIndex) != nil
        }
        #expect(rowStacks.count >= 1)

        // 훑기가 HStack 블록을 실제로 찾는지(대조군이 헛돌지 않는지).
        let sample = SourceLineScan(
            "HStack(spacing: 4) { Text(row.sourceText ?? \"}\"); Spacer(); Text(row.dateText) }")
        #expect(sample.blocks(after: "HStack").count == 1)
    }

    @Test("MY-07 V7 S18 출처 카드 page 132 → \"아주 작은 습관의 힘, 132쪽\"")
    func actionDetailSourceCardUsesComma() async throws {
        let api = FakeActionsAPI(
            todo: [],
            details: [
                .success(
                    ActionListFixtures.todo(
                        "act_1",
                        sources: [
                            ActionListFixtures.source(
                                highlightId: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132,
                                bookTitle: "아주 작은 습관의 힘")
                        ]))
            ]
        )
        let harness = ActionDetailHarness(id: "act_1", actionsAPI: api)

        await harness.model.onAppear()

        try #require(harness.model.sourceCards.count == 1)
        #expect(harness.model.sourceCards[0].label == "아주 작은 습관의 힘, 132쪽")
    }

    @Test("IOS-19 V8 서재 오늘의 문장 카드 page 132 → 출처 \"[책 제목], 132쪽\"")
    func libraryTodayCardSourceUsesComma() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(LibraryFixtures.full(todayReview: LibraryFixtures.todayReview(page: 132)))),
            directory: directory.url
        )

        await harness.model.onAppear()

        let card = try #require(harness.model.todayCard)
        #expect(card.source == "[책 제목], 132쪽")
        #expect(harness.model.todayReviewSourceText == "[책 제목], 132쪽")
    }

    @Test(
        """
        IOS-22 V31 복습 카드 연관 문장 page 48 → 출처 "다른 책, 48쪽", 줄 끝 chevron.right(소스 1번) \
        / page null → 책 제목만. 대조군: 따옴표는 복습 카드 문장에만(연관 문장 줄에 0번)
        """
    )
    func reviewCardSimilarShowsSourceLine() async throws {
        let withPage = ReviewCardHarness(
            api: ReviewCardDetailAPI(
                similar: [
                    .success([
                        SimilarHighlight(
                            id: "hl_31", text: "다른 책의 연관 문장", bookId: "bk_B", bookTitle: "다른 책", page: 48)
                    ])
                ]))
        await withPage.model.load()
        #expect(withPage.model.phase == .loaded)
        let row = try #require(withPage.model.similar)
        #expect(row.id == "hl_31")
        #expect(row.source == "다른 책, 48쪽")

        let noPage = ReviewCardHarness(
            api: ReviewCardDetailAPI(
                similar: [
                    .success([
                        SimilarHighlight(
                            id: "hl_32", text: "쪽수가 없는 연관 문장", bookId: "bk_B", bookTitle: "다른 책", page: nil)
                    ])
                ]))
        await noPage.model.load()
        let noPageRow = try #require(noPage.model.similar)
        #expect(noPageRow.source == "다른 책")

        // 줄 끝 화살표 하나.
        let view = SourceLineScan(
            try Self.sourceWithoutComments(at: "Chaekmeokja/Features/ReviewCard/ReviewCardView.swift"))
        #expect(view.literals.filter { $0 == "chevron.right" }.count == 1)

        // 대조군: 카드 문장은 따옴표로 감싸고, 연관 문장 줄(문장, 출처)에는 따옴표가 없다.
        let quotes: [Character] = ["\u{201C}", "\u{201D}"]
        let quoted = try #require(withPage.model.quotedText)
        #expect(quotes.allSatisfy { quoted.contains($0) })
        let similarTexts: [String?] = [row.text, row.source, noPageRow.text, noPageRow.source]
        #expect(similarTexts.allSatisfy { $0 != nil })
        #expect(similarTexts.compactMap { $0 }.filter { text in quotes.contains { text.contains($0) } } == [])
        // 화면이 연관 문장 줄에 따옴표를 붙이지 않는다(따옴표는 모델의 quotedText에서만 온다).
        #expect(view.literals.filter { text in quotes.contains { text.contains($0) } } == [])
        #expect(view.literals.filter { $0.contains("u{201C}") || $0.contains("u{201D}") } == [])
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func sourceWithoutComments(at path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `ios/` 아래 `folder`의 .swift 파일, `ios/` 기준 경로.
    private static func swiftFiles(in folder: String) throws -> [String] {
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let rootPath = iosRoot.standardizedFileURL.path + "/"
        let files = enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .map { $0.standardizedFileURL.path.replacingOccurrences(of: rootPath, with: "") }
            .sorted()
        try #require(!files.isEmpty)
        return files
    }

    /// 파일들의 문자열 리터럴(주석 뺌)에 "먹음"이 없다. 훑기가 리터럴을 찾는지도 본다.
    private static func expectNoEaten(in paths: [String]) throws {
        var found: [String] = []
        var literalCount = 0
        for path in paths {
            let literals = SourceLineScan(try sourceWithoutComments(at: path)).literals
            literalCount += literals.count
            for literal in literals where literal.contains("먹음") {
                found.append("\(path): \(literal)")
            }
        }
        #expect(found == [])
        #expect(literalCount > 0)
        // 대조군: 끼워 넣기 뒤의 "에 먹음"도 리터럴로 잡는다.
        #expect(SourceLineScan("let a = \"\\(day)에 먹음\"").literals.contains { $0.contains("먹음") })
    }
}

/// Swift 소스를 한 번 훑어 문자열 리터럴 내용과, 글자마다 코드(리터럴·주석 밖)인지를 낸다.
///
/// - 한 줄 리터럴(`"…"`), 여러 줄 리터럴(`"""…"""`), 이스케이프, `\(…)` 끼워 넣기 안의 리터럴을 안다.
/// - 괄호 짝 맞추기는 코드 글자만 센다.
private struct SourceLineScan {
    let chars: [Character]
    private(set) var literals: [String] = []
    private(set) var isCode: [Bool]

    init(_ source: String) {
        chars = Array(source)
        isCode = Array(repeating: false, count: chars.count)
        var index = 0
        while index < chars.count {
            if starts(with: "//", at: index) {
                while index < chars.count, chars[index] != "\n" { index += 1 }
            } else if starts(with: "/*", at: index) {
                index += 2
                while index < chars.count, !starts(with: "*/", at: index) { index += 1 }
                index = min(index + 2, chars.count)
            } else if chars[index] == "\"" {
                index = readLiteral(from: index)
            } else {
                isCode[index] = true
                index += 1
            }
        }
    }

    /// 코드 자리에서 `text`가 시작하는 수.
    func codeCount(of text: String) -> Int {
        codeIndices(of: text).count
    }

    /// 코드 자리의 `text`마다, 그 다음에 처음 오는 `{ … }` 블록의 안쪽.
    func blocks(after text: String) -> [String] {
        codeIndices(of: text).compactMap { start in
            var index = start + Array(text).count
            while index < chars.count, !(isCode[index] && chars[index] == "{") { index += 1 }
            guard index < chars.count, let close = matchingClose(of: index) else { return nil }
            return String(chars[(index + 1)..<close])
        }
    }

    private func codeIndices(of text: String) -> [Int] {
        chars.indices.filter { isCode[$0] && starts(with: text, at: $0) }
    }

    /// `start`의 `"`에서 시작하는 리터럴을 읽고 끝난 다음 자리를 돌려준다.
    private mutating func readLiteral(from start: Int) -> Int {
        let multiline = starts(with: "\"\"\"", at: start)
        var index = start + (multiline ? 3 : 1)
        var content = ""
        while index < chars.count {
            let char = chars[index]
            if char == "\\" {
                if index + 1 < chars.count, chars[index + 1] == "(" {
                    index = skipInterpolation(from: index + 2)
                } else {
                    if index + 1 < chars.count { content.append(chars[index + 1]) }
                    index += 2
                }
                continue
            }
            if multiline, starts(with: "\"\"\"", at: index) {
                index += 3
                break
            }
            if !multiline, char == "\"" {
                index += 1
                break
            }
            if !multiline, char == "\n" { break }
            content.append(char)
            index += 1
        }
        literals.append(content)
        return min(index, chars.count)
    }

    /// `\(` 다음 자리에서 짝 `)` 다음 자리까지 건너뛴다. 안의 리터럴도 모은다.
    private mutating func skipInterpolation(from start: Int) -> Int {
        var index = start
        var depth = 1
        while index < chars.count, depth > 0 {
            if chars[index] == "\"" {
                index = readLiteral(from: index)
                continue
            }
            if chars[index] == "(" { depth += 1 }
            if chars[index] == ")" { depth -= 1 }
            index += 1
        }
        return index
    }

    private func starts(with text: String, at index: Int) -> Bool {
        let needle = Array(text)
        guard index + needle.count <= chars.count else { return false }
        return Array(chars[index..<(index + needle.count)]) == needle
    }

    private func matchingClose(of open: Int) -> Int? {
        var depth = 0
        var cursor = open
        while cursor < chars.count {
            if isCode[cursor] {
                if chars[cursor] == "{" { depth += 1 }
                if chars[cursor] == "}" {
                    depth -= 1
                    if depth == 0 { return cursor }
                }
            }
            cursor += 1
        }
        return nil
    }
}
