import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 빈 탭과 가장 큰 글자의 줄(`2026-11-16-ios-qa13-polish` 10, 14).
/// 내 문장 도구를 숨기는 조건은 화면 모델로, 빈 상태 틀·탭 제목 그림·줄 배치는 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct EmptyAndLargeTextTests {
    private typealias Fixtures = MySentencesFixtures

    @Test(
        """
        MY-01 V13 문장 0개, 검색어 없음, 책 거르기 없음 → 빈 상태 "아직 남긴 문장이 없어요", showsTools false \
        / 문장 0개지만 검색어 있음 → showsTools true, "찾는 문장이 없어요" / 1개 → showsTools true. \
        대조군: 한 책으로 거른 0개 → showsTools true, MySentencesView.swift가 showsTools를 씀
        """
    )
    func mySentencesHidesToolsOnlyWhenNothingSaved() async throws {
        // 문장 0개, 검색어 없음, 책 거르기 없음
        let emptyAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let empty = MySentencesFilterHarness(highlightsAPI: emptyAPI)
        await empty.model.onAppear()

        #expect(emptyAPI.calls == [HighlightListCall(bookId: nil, query: nil, cursor: nil)])
        #expect(empty.model.bookId == nil)
        #expect(empty.model.rows.isEmpty)
        #expect(empty.model.emptyState?.title == "아직 남긴 문장이 없어요")
        #expect(empty.model.showsTools == false)

        // 같은 0개에서 검색어 있음 → 찾지 못함 안내와 도구
        await empty.model.searchTextChanged("없는낱말")

        #expect(emptyAPI.calls.last == HighlightListCall(bookId: nil, query: "없는낱말", cursor: nil))
        #expect(empty.model.rows.isEmpty)
        #expect(empty.model.emptyState?.title == "찾는 문장이 없어요")
        #expect(empty.model.showsTools == true)

        // 문장 1개
        let oneAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page(Fixtures.highlights(from: 1, count: 1))))
        let one = MySentencesFilterHarness(highlightsAPI: oneAPI)
        await one.model.onAppear()

        #expect(one.model.rows.count == 1)
        #expect(one.model.emptyState == nil)
        #expect(one.model.showsTools == true)

        // 대조군: 책 거르기가 있으면 0개여도 도구를 그린다.
        let filteredAPI = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let filtered = MySentencesFilterHarness(highlightsAPI: filteredAPI, bookId: "bk_A")
        await filtered.model.onAppear()

        #expect(filteredAPI.calls == [HighlightListCall(bookId: "bk_A", query: nil, cursor: nil)])
        #expect(filtered.model.rows.isEmpty)
        #expect(filtered.model.emptyState?.title == "이 책에 남긴 문장이 없어요")
        #expect(filtered.model.showsTools == true)

        // 대조군: 화면이 그 값으로 도구를 가른다.
        let view = try Self.sourceWithoutComments(at: Self.mySentencesView)
        #expect(Self.count(of: "showsTools", in: view) >= 1)
    }

    @Test(
        """
        MY-01 V14 소스: 세 빈 상태(ContentUnavailableView 식과 그 수식어)에 DSColor.surface·rect(cornerRadius 0번, \
        내 문장·해보기 빈 상태에 dsSecondary "서재로 가기" 1번씩, 서재 빈 상태 본문에 버튼 0번 / \
        문구 "아직 읽는 책이 없어요", "아직 남긴 문장이 없어요", "아직 해볼 것이 없어요" 각 1번
        """
    )
    func emptyStatesShareOneFrameWithoutCard() throws {
        let library = try Self.sourceWithoutComments(at: Self.libraryView)
        let sentences = try Self.sourceWithoutComments(at: Self.mySentencesView)
        let actions = try Self.sourceWithoutComments(at: Self.actionListView)

        // 서재: "아직 읽는 책이 없어요"를 그리는 ContentUnavailableView 식
        let libraryEmpty = try Self.emptyStateExpression(containing: "\"아직 읽는 책이 없어요\"", in: library)
        #expect(Self.count(of: "DSColor.surface", in: libraryEmpty) == 0)
        #expect(Self.count(of: "rect(cornerRadius", in: libraryEmpty) == 0)
        #expect(Self.count(of: "Button", in: libraryEmpty) == 0)

        // 내 문장, 해보기: "서재로 가기"를 그리는 ContentUnavailableView 식
        for (name, source) in [("MySentencesView", sentences), ("ActionListView", actions)] {
            #expect(Self.count(of: "\"서재로 가기\"", in: source) == 1, "\(name)")
            let emptyState = try Self.emptyStateExpression(containing: "\"서재로 가기\"", in: source)
            #expect(Self.count(of: "DSColor.surface", in: emptyState) == 0, "\(name)")
            #expect(Self.count(of: "rect(cornerRadius", in: emptyState) == 0, "\(name)")
            #expect(Self.isSecondaryButton("\"서재로 가기\"", in: emptyState), "\(name)")
        }

        // 문구 그대로
        let app = try Self.appSourcesWithoutComments()
        #expect(Self.count(of: "\"아직 읽는 책이 없어요\"", in: app) == 1)
        #expect(Self.count(of: "\"아직 남긴 문장이 없어요\"", in: app) == 1)
        #expect(Self.count(of: "\"아직 해볼 것이 없어요\"", in: app) == 1)

        // 대조군: 같은 식 찾기가 카드 배경과 다른 버튼 모양을 잡는다.
        let carded = """
            ContentUnavailableView {
                Label("빈", systemImage: "x")
            } actions: {
                Button("서재로 가기") { go() }
                    .dsPrimary()
            }
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            Text("다음")
            """
        let cardedExpression = try Self.emptyStateExpression(containing: "\"서재로 가기\"", in: carded)
        #expect(Self.count(of: "DSColor.surface", in: cardedExpression) == 1)
        #expect(Self.count(of: "Text(\"다음\")", in: cardedExpression) == 0)
        #expect(Self.isSecondaryButton("\"서재로 가기\"", in: cardedExpression) == false)
    }

    @Test(
        """
        MY-06 V15 해보기 탭 제목 그림: ActionListView.swift에 .tabObject( 1번, 목록(List)이 아니라 \
        빈 상태·불러오는 중도 담는 뷰 위. 대조군: 서재·내 문장도 .tabObject(title: 1번 이상
        """
    )
    func actionTabTitleObjectCoversEveryPhase() throws {
        let actions = try Self.sourceWithoutComments(at: Self.actionListView)
        #expect(Self.count(of: ".tabObject(", in: actions) == 1)

        let head = try #require(Self.chainHead(ofModifier: ".tabObject(", in: actions))
        #expect(!head.hasPrefix("List"), "tabObject가 걸린 식: \(head)")
        if let firstLine = Self.firstLine(ofViewProperty: head, in: actions) {
            #expect(!firstLine.hasPrefix("List"), "\(head)의 첫 줄: \(firstLine)")
        }

        // 대조군: 서재와 내 문장이 같은 방식으로 그린다.
        let library = try Self.sourceWithoutComments(at: Self.libraryView)
        let sentences = try Self.sourceWithoutComments(at: Self.mySentencesView)
        #expect(Self.count(of: ".tabObject(title:", in: library) >= 1)
        #expect(Self.count(of: ".tabObject(title:", in: sentences) >= 1)

        // 대조군: 같은 머리 찾기가 목록에 건 것을 잡는다.
        let onList = """
                List {
                    Text("줄")
                }
                .refreshable { await load() }
                .tabObject(title: title) { CheckBadgeObject() }
            """
        #expect(Self.chainHead(ofModifier: ".tabObject(", in: onList) == "List {")
    }

    @Test(
        """
        MY-01 V18 MySentencesView.swift 정렬 줄과 ActionListView.swift 메타 줄에 ViewThatFits 1번 이상씩. \
        대조군: 두 파일에 isAccessibilitySize로 가르는 분기 0번
        """
    )
    func sortAndMetaRowsFitByWidth() throws {
        let sentences = try Self.sourceWithoutComments(at: Self.mySentencesView)
        let actions = try Self.sourceWithoutComments(at: Self.actionListView)

        #expect(Self.count(of: "ViewThatFits", in: sentences) >= 1)
        #expect(Self.count(of: "ViewThatFits", in: actions) >= 1)

        #expect(Self.count(of: "isAccessibilitySize", in: sentences) == 0)
        #expect(Self.count(of: "isAccessibilitySize", in: actions) == 0)
    }

    // MARK: - 소스 읽기

    private static let libraryView = "Chaekmeokja/Features/Library/LibraryView.swift"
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

    /// `needle` 앞의 가장 가까운 `ContentUnavailableView`부터 그 식 끝까지(괄호, 뒤 클로저, `라벨:` 클로저,
    /// `.수식어(…)` 사슬). 식이 `needle`을 담지 않으면 실패한다.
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
                // `description:`, `actions:` 같은 뒤 클로저 라벨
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

    /// `modifier`가 붙은 수식어 사슬의 머리 줄(앞뒤 공백 뺌). 같은 들여쓰기에서 위로 올라가며
    /// `.`과 `}`로 시작하지 않는 첫 줄이다.
    private static func chainHead(ofModifier modifier: String, in source: String) -> String? {
        let lines = source.components(separatedBy: "\n")
        guard let modifierLine = lines.firstIndex(where: { $0.contains(modifier) }) else { return nil }
        let indent = indentation(of: lines[modifierLine])
        var index = modifierLine - 1
        while index >= 0 {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            defer { index -= 1 }
            if trimmed.isEmpty { continue }
            let lineIndent = indentation(of: line)
            if lineIndent > indent { continue }
            if lineIndent < indent { return nil }
            if trimmed.hasPrefix(".") || trimmed.hasPrefix("}") { continue }
            return trimmed
        }
        return nil
    }

    /// 머리가 뷰 속성 이름 하나(`list`, `content`)면 그 속성 몸의 첫 줄. 아니면 nil.
    private static func firstLine(ofViewProperty head: String, in source: String) -> String? {
        guard head.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }
        let lines = source.components(separatedBy: "\n")
        guard let declaration = lines.firstIndex(where: { $0.contains("var \(head): some View {") }) else {
            return nil
        }
        return lines[(declaration + 1)...]
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty }
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }
}
