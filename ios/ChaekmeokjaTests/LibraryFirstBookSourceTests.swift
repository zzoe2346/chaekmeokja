import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 첫 책 카드(LIB-08)의 소스 검사. 주석 줄은 빼고 읽는다.
@Suite
@MainActor
struct LibraryFirstBookSourceTests {
    @Test(
        """
        LIB-08 V9 소스: "아직 읽는 책이 없어요" 앱 전체 0번, LibraryView.swift에 "추가하고 독서 시작" 0번, \
        LibraryModel.swift에 1번. 대조군: 내 문장·해보기 빈 상태(카드 배경 0번, dsSecondary "서재로 가기" 1번, 문구 각 1번)
        """
    )
    func oldEmptyStateGoneAndTitleInModel() throws {
        let app = try Self.appSourcesWithoutComments()
        let view = try Self.sourceWithoutComments(at: Self.libraryView)
        let model = try Self.sourceWithoutComments(at: Self.libraryModel)

        #expect(Self.count(of: "아직 읽는 책이 없어요", in: app) == 0)
        #expect(Self.count(of: "추가하고 독서 시작", in: view) == 0)
        #expect(Self.count(of: "\"추가하고 독서 시작\"", in: model) == 1)

        // 대조군: 내 문장·해보기 빈 상태는 그대로
        let sentences = try Self.sourceWithoutComments(at: Self.mySentencesView)
        let actions = try Self.sourceWithoutComments(at: Self.actionListView)
        for (name, source) in [("MySentencesView", sentences), ("ActionListView", actions)] {
            #expect(Self.count(of: "\"서재로 가기\"", in: source) == 1, "\(name)")
            let emptyState = try Self.emptyStateExpression(containing: "\"서재로 가기\"", in: source)
            #expect(Self.count(of: "DSColor.surface", in: emptyState) == 0, "\(name)")
            #expect(Self.count(of: "rect(cornerRadius", in: emptyState) == 0, "\(name)")
            #expect(Self.isSecondaryButton("\"서재로 가기\"", in: emptyState), "\(name)")
        }
        #expect(Self.count(of: "\"아직 남긴 문장이 없어요\"", in: app) == 1)
        #expect(Self.count(of: "\"아직 해볼 것이 없어요\"", in: app) == 1)
    }

    @Test(
        """
        LIB-08 V13 소스: FirstBookSection에 TextField 1번, "저자" 0번, .autocorrectionDisabled() 1번, \
        Button( 은 "그 책으로 독서 시작" 하나뿐, .onSubmit 1번이고 그 안에서 tapStartButton(). \
        대조군: 제목 "" → tapStartButton() 뒤 POST /books 0번
        """
    )
    func firstBookSectionHasTitleFieldOnly() async throws {
        let view = try Self.sourceWithoutComments(at: Self.libraryView)
        let section = try Self.structBody(named: "FirstBookSection", in: view)

        #expect(Self.count(of: "TextField", in: section) == 1)
        #expect(Self.count(of: "\"저자\"", in: section) == 0)
        #expect(Self.count(of: ".autocorrectionDisabled()", in: section) == 1)

        // 버튼은 같은 책 안내의 "그 책으로 독서 시작" 하나
        let buttons = Self.standaloneRanges(of: "Button(", in: section)
        #expect(buttons.count == 1)
        #expect(Self.standaloneRanges(of: "Button {", in: section).isEmpty)
        let buttonStart = try #require(buttons.first)
        let button = Self.viewExpression(from: buttonStart.lowerBound, in: section)
        #expect(button.contains("\"그 책으로 독서 시작\""), "Button 식: \(button)")

        // 이동 키
        #expect(Self.count(of: ".onSubmit", in: section) == 1)
        let submit = try #require(Self.block(after: ".onSubmit", in: section))
        #expect(submit.contains("tapStartButton()"), "onSubmit 식: \(submit)")

        // 대조군: 제목이 비면 이동 키나 버튼으로도 POST /books가 가지 않는다.
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(FirstBookFixtures.noBooks)),
            bookAddAPI: bookAddAPI,
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = ""
        await harness.model.tapStartButton()
        await BookPickerWaiting.settle()

        #expect(bookAddAPI.callCount == 0)
        #expect(harness.sessionStartAPI.callCount == 0)
    }

    // MARK: - 소스 읽기

    private static let libraryView = "Chaekmeokja/Features/Library/LibraryView.swift"
    private static let libraryModel = "Chaekmeokja/Features/Library/LibraryModel.swift"
    private static let mySentencesView = "Chaekmeokja/Features/MySentences/MySentencesView.swift"
    private static let actionListView = "Chaekmeokja/Features/Actions/ActionListView.swift"

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        try withoutCommentLines(String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8))
    }

    private static func withoutCommentLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `Chaekmeokja/` 아래 모든 `.swift`를 주석 줄을 빼고 이어 붙인 것.
    private static func appSourcesWithoutComments() throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        try #require(!files.isEmpty)
        return try files.map { try withoutCommentLines(String(contentsOf: $0, encoding: .utf8)) }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `needle`이 나온 자리 중 바로 앞이 식별자 글자(글자, 숫자, `_`)가 아닌 것만. `tapStartButton(`은 `Button(`으로 치지 않는다.
    private static func standaloneRanges(of needle: String, in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var searchStart = text.startIndex
        while let range = text.range(of: needle, range: searchStart..<text.endIndex) {
            searchStart = range.upperBound
            if range.lowerBound > text.startIndex {
                let previous = text[text.index(before: range.lowerBound)]
                if previous.isLetter || previous.isNumber || previous == "_" { continue }
            }
            ranges.append(range)
        }
        return ranges
    }

    /// `struct <name>`부터 그 몸의 닫는 괄호까지. 없으면 실패한다.
    private static func structBody(named name: String, in source: String) throws -> String {
        let start = try #require(source.range(of: "struct \(name)"), "struct \(name) 없음")
        let chars = Array(source[start.lowerBound...])
        let open = try #require(chars.firstIndex(of: "{"), "struct \(name)의 몸 없음")
        return String(chars[0...closingIndex(chars, from: open)])
    }

    /// `needle` 뒤 첫 `{`부터 그 짝 `}`까지. `{`가 없으면 nil.
    private static func block(after needle: String, in source: String) -> String? {
        guard let range = source.range(of: needle) else { return nil }
        let chars = Array(source[range.upperBound...])
        guard let open = chars.firstIndex(of: "{") else { return nil }
        return String(chars[open...closingIndex(chars, from: open)])
    }

    /// `needle` 앞의 가장 가까운 `ContentUnavailableView`부터 그 식 끝까지. 식이 `needle`을 담지 않으면 실패한다.
    private static func emptyStateExpression(containing needle: String, in source: String) throws -> String {
        let needleRange = try #require(source.range(of: needle), "\(needle) 없음")
        let start = try #require(
            source[..<needleRange.lowerBound].range(of: "ContentUnavailableView", options: .backwards),
            "\(needle) 앞에 ContentUnavailableView 없음"
        )
        let expression = viewExpression(from: start.lowerBound, in: source)
        try #require(expression.contains(needle), "\(needle)이 ContentUnavailableView 식 밖에 있음")
        return expression
    }

    /// `label` 버튼 뒤, 다음 `Button` 앞에 `.dsSecondary()`가 있는지.
    private static func isSecondaryButton(_ label: String, in expression: String) -> Bool {
        guard let range = expression.range(of: label) else { return false }
        var rest = expression[range.upperBound...]
        if let next = rest.range(of: "Button") {
            rest = rest[..<next.lowerBound]
        }
        return rest.contains(".dsSecondary()")
    }

    /// `start`의 이름부터 괄호, 뒤 클로저, `라벨:` 클로저, `.수식어(…)` 사슬 끝까지.
    private static func viewExpression(from start: String.Index, in source: String) -> String {
        let chars = Array(source[start...])
        var index = 0
        index = identifierEnd(chars, from: index)
        while true {
            var next = index
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count else { break }
            let char = chars[next]
            if char == "(" || char == "{" {
                index = closingIndex(chars, from: next) + 1
            } else if char == "." {
                let end = identifierEnd(chars, from: next + 1)
                guard end > next + 1 else { break }
                index = end
            } else if char.isLetter {
                var end = identifierEnd(chars, from: next)
                guard end < chars.count, chars[end] == ":" else { break }
                end += 1
                var brace = end
                while brace < chars.count, chars[brace].isWhitespace { brace += 1 }
                guard brace < chars.count, chars[brace] == "{" else { break }
                index = end
            } else {
                break
            }
        }
        return String(chars[0..<min(index, chars.count)])
    }

    private static func identifierEnd(_ chars: [Character], from start: Int) -> Int {
        var index = start
        while index < chars.count, chars[index].isLetter || chars[index].isNumber || chars[index] == "_" {
            index += 1
        }
        return index
    }

    /// `start`의 여는 괄호와 짝인 닫는 괄호 자리. 짝이 없으면 끝.
    private static func closingIndex(_ chars: [Character], from start: Int) -> Int {
        var depth = 0
        var index = start
        while index < chars.count {
            switch chars[index] {
            case "(", "{", "[": depth += 1
            case ")", "}", "]":
                depth -= 1
                if depth == 0 { return index }
            default: break
            }
            index += 1
        }
        return chars.count - 1
    }
}
