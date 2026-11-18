import Foundation
import Testing

/// 첫 책 카드(LIB-08)의 키보드 내리기와 화면 문서 검사.
@Suite
struct LibraryFirstBookKeyboardTests {
    @Test(
        """
        LIB-08 V12 소스: ios 아래 "PrototypeEmptyLibrary", "previewsFirstBook" 0줄. \
        대조군: Features/Library 아래 "scrollDismissesKeyboard" 1줄
        """
    )
    func prototypeGoneAndListDismissesKeyboard() throws {
        // git grep처럼 주석 줄도 센다. 이 테스트 폴더와 빌드 결과는 빼고 읽는다.
        let iosLines = try Self.textLines(under: Self.iosRoot, skipping: Self.skippedFolders)
        try #require(!iosLines.isEmpty)
        #expect(iosLines.filter { $0.text.contains("PrototypeEmptyLibrary") }.map(\.place) == [])
        #expect(iosLines.filter { $0.text.contains("previewsFirstBook") }.map(\.place) == [])

        // 대조군: 목록을 끌면 키보드가 내려간다.
        let library = Self.iosRoot.appendingPathComponent("Chaekmeokja/Features/Library", isDirectory: true)
        let libraryLines = try Self.textLines(under: library, skipping: [])
        try #require(!libraryLines.isEmpty)
        let dismissLines = libraryLines.filter { $0.text.contains("scrollDismissesKeyboard") }
        #expect(dismissLines.count == 1, "\(dismissLines.map(\.place))")
    }

    @Test(
        """
        LIB-08 V14 소스: 카드 행에 .contentShape와 .onTapGesture 각 1번, 그 안에서 제목 칸 포커스를 false로 둠. \
        대조군: 제목 TextField 식에 onTapGesture 0번, FirstBookSection에 dsGlass·book.fill 0번
        """
    )
    func cardRowTapClearsTitleFocus() throws {
        let view = try Self.sourceWithoutComments(at: Self.libraryView)
        let section = try Self.structBody(named: "FirstBookSection", in: view)

        // 제목 칸 포커스: @FocusState 하나를 제목 칸이 쓴다.
        let focusName = try #require(Self.focusStateName(in: section), "FirstBookSection에 @FocusState 없음")
        let fieldStart = try #require(Self.standaloneRanges(of: "TextField", in: section).first, "TextField 없음")
        let field = Self.viewExpression(from: fieldStart.lowerBound, in: section)
        #expect(field.contains(".focused($\(focusName)"), "TextField 식: \(field)")

        // 카드 행: Section { … }의 첫 행
        let row = try Self.firstRow(ofSectionIn: section)
        #expect(Self.count(of: ".contentShape", in: row) == 1, "카드 행: \(row)")
        #expect(Self.count(of: ".onTapGesture", in: row) == 1, "카드 행: \(row)")
        let tap = try #require(Self.block(after: ".onTapGesture", in: row), "onTapGesture 클로저 없음")
        #expect(Self.assignsFalse(to: focusName, in: tap), "onTapGesture 식: \(tap)")

        // 대조군: 제목 칸을 누르는 것은 칸이 받는다. 떠 있는 버튼은 카드에 없다.
        #expect(Self.count(of: "onTapGesture", in: field) == 0, "TextField 식: \(field)")
        #expect(Self.count(of: "dsGlass", in: section) == 0)
        #expect(Self.count(of: "book.fill", in: section) == 0)
    }

    @Test(
        """
        LIB-08 QA 소스: 카드의 "그 책으로 독서 시작" 버튼 식에 .buttonStyle(.borderless) 1번. \
        대조군: 카드 행의 키보드 내리기 .onTapGesture는 1번 남음
        """
    )
    func duplicateStartButtonTakesItsOwnTap() throws {
        let view = try Self.sourceWithoutComments(at: Self.libraryView)
        let section = try Self.structBody(named: "FirstBookSection", in: view)

        // 시뮬레이터 QA: 409 뒤 이 버튼을 눌러도 카드 행의 탭 제스처가 가져가 세션이 열리지 않았다.
        let buttonStart = try #require(
            Self.standaloneRanges(of: "Button", in: section).first {
                section[$0.lowerBound...].hasPrefix("Button(\"그 책으로 독서 시작\")")
            },
            "\"그 책으로 독서 시작\" 버튼 없음"
        )
        let button = Self.viewExpression(from: buttonStart.lowerBound, in: section)
        #expect(Self.count(of: ".buttonStyle(.borderless)", in: button) == 1, "버튼 식: \(button)")

        // 대조군: 키보드 내리기는 그대로다.
        let row = try Self.firstRow(ofSectionIn: section)
        #expect(Self.count(of: ".onTapGesture", in: row) == 1, "카드 행: \(row)")
    }

    @Test(
        """
        LIB-08 QA 소스: 서재 목록은 키보드를 손가락을 따라 내린다(.interactively 1번). \
        대조군: .scrollDismissesKeyboard(.immediately) 0번
        """
    )
    func listDismissesKeyboardInteractively() throws {
        // .immediately는 끌기 시작하자마자 키보드가 한 번에 사라져 갑작스러웠다.
        let view = try Self.sourceWithoutComments(at: Self.libraryView)
        #expect(Self.count(of: ".scrollDismissesKeyboard(.interactively)", in: view) == 1)
        #expect(Self.count(of: ".scrollDismissesKeyboard(.immediately)", in: view) == 0)
    }

    @Test(
        """
        LIB-08 V15 문서: screens.md, design-system.md에 "추가하고 독서 시작" 각 1줄 이상. \
        대조군: screens.md에 "아직 읽는 책이 없어요" 0줄
        """
    )
    func docsNameFirstBookButton() throws {
        let screens = try Self.lines(of: "docs/common/screens.md")
        let designSystem = try Self.lines(of: "docs/design/design-system.md")

        #expect(screens.filter { $0.contains("추가하고 독서 시작") }.count >= 1)
        #expect(designSystem.filter { $0.contains("추가하고 독서 시작") }.count >= 1)

        // 대조군: 예전 빈 화면 문구는 화면 문서에서 지운다.
        #expect(screens.filter { $0.contains("아직 읽는 책이 없어요") } == [])
    }

    // MARK: - 파일 읽기

    private static let libraryView = "Chaekmeokja/Features/Library/LibraryView.swift"

    /// V12에서 읽지 않는 폴더. 이 테스트 폴더는 찾는 낱말을 스스로 담는다.
    private static let skippedFolders: Set<String> = ["ChaekmeokjaTests", "build", ".build", "DerivedData"]

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var repositoryRoot: URL {
        iosRoot.deletingLastPathComponent()
    }

    private struct Line {
        let place: String
        let text: String
    }

    /// `folder` 아래 UTF-8로 읽히는 파일의 모든 줄. 이름이 `skipping`에 있는 폴더는 건너뛴다.
    private static func textLines(under folder: URL, skipping: Set<String>) throws -> [Line] {
        let enumerator = try #require(
            FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isDirectoryKey])
        )
        var lines: [Line] = []
        for case let url as URL in enumerator {
            let isDirectory = (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDirectory {
                if skipping.contains(url.lastPathComponent) { enumerator.skipDescendants() }
                continue
            }
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            for (number, line) in text.components(separatedBy: .newlines).enumerated() {
                lines.append(Line(place: "\(url.lastPathComponent):\(number + 1)", text: line))
            }
        }
        return lines
    }

    private static func lines(of repositoryPath: String) throws -> [String] {
        try String(contentsOf: repositoryRoot.appendingPathComponent(repositoryPath), encoding: .utf8)
            .components(separatedBy: .newlines)
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        try withoutCommentLines(String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8))
    }

    private static func withoutCommentLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    // MARK: - 소스 조각

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `@FocusState` 뒤 `var <이름>`의 이름.
    private static func focusStateName(in source: String) -> String? {
        guard let attribute = source.range(of: "@FocusState") else { return nil }
        let rest = source[attribute.upperBound...]
        guard let keyword = rest.range(of: "var ") else { return nil }
        let chars = Array(rest[keyword.upperBound...].drop { $0.isWhitespace })
        let end = identifierEnd(chars, from: 0)
        return end > 0 ? String(chars[0..<end]) : nil
    }

    /// `<name> = false`가 있는지. 앞뒤 빈칸 수는 따지지 않고, 이름 앞에 식별자 글자가 붙은 것은 치지 않는다.
    private static func assignsFalse(to name: String, in text: String) -> Bool {
        for range in standaloneRanges(of: name, in: text) {
            let rest = text[range.upperBound...].drop { $0 == " " }
            guard rest.hasPrefix("="), !rest.hasPrefix("==") else { continue }
            let value = rest.dropFirst().drop { $0 == " " }
            guard value.hasPrefix("false") else { continue }
            guard let after = value.dropFirst("false".count).first else { return true }
            if !(after.isLetter || after.isNumber || after == "_") { return true }
        }
        return false
    }

    /// 몸 안 첫 `Section {`의 첫 행. 그 행은 `VStack` 식(수식어 사슬까지)이어야 한다.
    private static func firstRow(ofSectionIn source: String) throws -> String {
        let sectionStart = try #require(standaloneRanges(of: "Section", in: source).first, "Section 없음")
        let body = try #require(
            block(after: "Section", in: String(source[sectionStart.lowerBound...])),
            "Section 몸 없음"
        )
        let inside = body.dropFirst().drop { $0.isWhitespace }
        try #require(inside.hasPrefix("VStack"), "Section 첫 행이 VStack이 아님: \(inside.prefix(80))")
        return viewExpression(from: inside.startIndex, in: body)
    }

    /// `needle`이 나온 자리 중 바로 앞이 식별자 글자(글자, 숫자, `_`)가 아닌 것만.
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
