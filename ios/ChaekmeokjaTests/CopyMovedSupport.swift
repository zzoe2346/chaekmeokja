import Foundation
import Testing

/// 화면 문구를 카탈로그로 옮긴 뒤(SEO-161) 옛 소스 테스트의 판정을 심볼로 다시 보는 도우미.
/// `CopyMovedSourceTests`, `CopyMovedWordingTests`, `CopyMovedBehaviorTests`가 같이 쓴다.
enum MovedCopy {
    // MARK: - 읽기

    static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 기준 경로의 파일 글자 그대로(주석 포함).
    static func read(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/` 기준 경로의 파일에서 앞 공백 뒤 `//`로 시작하는 줄을 뺀 것.
    static func code(_ path: String) throws -> String {
        withoutCommentLines(try read(path))
    }

    static func withoutCommentLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `ios/<folder>` 아래 모든 `.swift`의 `ios/` 기준 경로.
    static func swiftFiles(in folder: String) throws -> [String] {
        let root = iosRoot.standardizedFileURL.path
        let base = iosRoot.appendingPathComponent(folder)
        let enumerator = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        return enumerator.compactMap { item in
            guard let url = item as? URL, url.pathExtension == "swift" else { return nil }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else { return nil }
            return String(path.dropFirst(root.count + 1))
        }
        .sorted()
    }

    static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    // MARK: - 카탈로그 심볼

    /// 키의 점을 없애고 조각 첫 글자를 대문자로 이은 lowerCamel(`launch.failed.title` → `launchFailedTitle`).
    static func symbol(for key: String) -> String {
        let parts = key.split(separator: ".").map(String.init)
        guard let first = parts.first else { return "" }
        return first + parts.dropFirst().map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined()
    }

    /// 생성 심볼 이름(점 없이) → 그 키의 ko 값들.
    static func symbolValues() throws -> [String: [String]] {
        let catalog = try CopySupport.loadCatalog()
        var result: [String: [String]] = [:]
        for (key, values) in catalog.koValues {
            result[symbol(for: key), default: []] += values
        }
        return result
    }

    /// 소스에 `.심볼`로 쓰인 카탈로그 심볼들의 ko 값(쓰인 수만큼).
    static func usedValues(in source: String, symbols: [String: [String]]) -> [String] {
        var values: [String] = []
        let chars = Array(source)
        var index = 0
        while index < chars.count {
            if chars[index] == "." {
                let end = identifierEnd(chars, from: index + 1)
                if end > index + 1 {
                    let name = String(chars[(index + 1)..<end])
                    values += symbols[name] ?? []
                    index = end
                    continue
                }
            }
            index += 1
        }
        return values
    }

    /// 소스가 그 글자를 화면에 보이는지: 주석 밖 문자열 글자 또는 쓰인 카탈로그 심볼의 값에 `text`가 든 수.
    static func shownCount(of text: String, in source: String, symbols: [String: [String]]) -> Int {
        let literals = CopySupport.literals(in: source).map(\.text).filter { $0.contains(text) }
        let values = usedValues(in: source, symbols: symbols).filter { $0.contains(text) }
        return literals.count + values.count
    }

    /// 카탈로그에서 ko 값에 `text`가 든 키.
    static func catalogKeys(containing text: String) throws -> [String] {
        let catalog = try CopySupport.loadCatalog()
        return catalog.koValues.filter { _, values in values.contains { $0.contains(text) } }.keys.sorted()
    }

    // MARK: - 닫기 버튼

    /// `Button(role: .close)` 줄마다, 그 줄부터 3줄 안의 `.accessibilityLabel(String(localized: .심볼))` 값이
    /// "닫기"가 아닌 곳. `closeCount`는 `Button(role: .close)` 줄 수.
    static func unlabeledCloseButtons(
        in files: [String], symbols: [String: [String]]
    ) throws -> (closeCount: Int, unlabeled: [String]) {
        var closeCount = 0
        var unlabeled: [String] = []
        for file in files {
            let lines = try code(file).components(separatedBy: .newlines)
            for (index, line) in lines.enumerated() where line.contains("Button(role: .close)") {
                closeCount += 1
                let window = lines[index..<min(index + 4, lines.count)].joined(separator: "\n")
                if !labelValues(in: window, symbols: symbols).contains("닫기") {
                    unlabeled.append("\((file as NSString).lastPathComponent):\(index + 1)")
                }
            }
        }
        return (closeCount, unlabeled)
    }

    /// `.accessibilityLabel(String(localized: .심볼))`의 값들.
    static func labelValues(in text: String, symbols: [String: [String]]) -> [String] {
        let prefix = ".accessibilityLabel(String(localized: ."
        var values: [String] = []
        var searchStart = text.startIndex
        while let found = text.range(of: prefix, range: searchStart..<text.endIndex) {
            let chars = Array(text[found.upperBound...])
            let name = String(chars[0..<identifierEnd(chars, from: 0)])
            values += symbols[name] ?? []
            searchStart = found.upperBound
        }
        return values
    }

    // MARK: - 식 찾기

    /// `needle`이 나온 자리 중 바로 앞이 식별자 글자(글자, 숫자, `_`)가 아닌 것만.
    static func standaloneRanges(of needle: String, in text: String) -> [Range<String.Index>] {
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

    /// `needle` 뒤 첫 `{`부터 그 짝 `}`까지. `{`가 없으면 nil.
    static func block(after needle: String, in source: String) -> String? {
        guard let range = source.range(of: needle) else { return nil }
        let chars = Array(source[range.upperBound...])
        guard let open = chars.firstIndex(of: "{") else { return nil }
        return String(chars[open...closingIndex(chars, from: open)])
    }

    /// `struct <name>`부터 그 몸의 닫는 괄호까지.
    static func structBody(named name: String, in source: String) throws -> String {
        let start = try #require(source.range(of: "struct \(name)"), "struct \(name) 없음")
        let chars = Array(source[start.lowerBound...])
        let open = try #require(chars.firstIndex(of: "{"), "struct \(name)의 몸 없음")
        return String(chars[0...closingIndex(chars, from: open)])
    }

    /// `name(`으로 시작하는 호출 식마다 그 식 끝까지(괄호, 뒤 클로저, `라벨:` 클로저, `.수식어(…)` 사슬).
    static func calls(named name: String, in source: String) -> [String] {
        standaloneRanges(of: "\(name)(", in: source).map { viewExpression(from: $0.lowerBound, in: source) }
    }

    /// `start`의 이름부터 괄호, 뒤 클로저, `라벨:` 클로저, `.수식어(…)` 사슬 끝까지.
    static func viewExpression(from start: String.Index, in source: String) -> String {
        let chars = Array(source[start...])
        var index = identifierEnd(chars, from: 0)
        while true {
            var next = index
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count else { break }
            let char = chars[next]
            if char == "(" || char == "{" {
                // 줄을 바꾼 뒤의 `(`, `{`는 다음 문장이라 넣지 않는다.
                if char == "(", chars[index..<next].contains(where: \.isNewline) { break }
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

    static func identifierEnd(_ chars: [Character], from start: Int) -> Int {
        var index = start
        while index < chars.count, chars[index].isLetter || chars[index].isNumber || chars[index] == "_" {
            index += 1
        }
        return index
    }

    /// `start`의 여는 괄호와 짝인 닫는 괄호 자리. 문자열 안의 괄호는 세지 않는다. 짝이 없으면 끝.
    static func closingIndex(_ chars: [Character], from start: Int) -> Int {
        var depth = 0
        var inString = false
        var index = start
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "(", "{", "[": depth += 1
                case ")", "}", "]":
                    depth -= 1
                    if depth == 0 { return index }
                default: break
                }
            }
            index += 1
        }
        return chars.count - 1
    }

    /// `needle` 앞의 가장 가까운 `ContentUnavailableView`부터 그 식 끝까지. 식이 `needle`을 담지 않으면 실패한다.
    static func emptyStateExpression(containing needle: String, in source: String) throws -> String {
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
    static func isSecondaryButton(_ label: String, in expression: String) -> Bool {
        guard let range = expression.range(of: label) else { return false }
        var rest = expression[range.upperBound...]
        if let next = rest.range(of: "Button") {
            rest = rest[..<next.lowerBound]
        }
        return rest.contains(".dsSecondary()")
    }

    // MARK: - 감싼 줄

    /// 그 줄을 감싼 줄들(안쪽부터, 앞뒤 공백 뺌). 위로 올라가며 들여쓰기가 더 얕은 첫 줄을 차례로 모은다.
    static func enclosingHeads(ofLineAt lineIndex: Int, in lines: [String]) -> [String] {
        var heads: [String] = []
        var indent = indentation(of: lines[lineIndex])
        var index = lineIndex - 1
        while index >= 0, indent > 0 {
            let line = lines[index]
            index -= 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let lineIndent = indentation(of: line)
            if lineIndent < indent {
                heads.append(trimmed)
                indent = lineIndent
            }
        }
        return heads
    }

    static func enclosingHeads(ofFirstLineContaining needle: String, in source: String) -> [String] {
        let lines = source.components(separatedBy: "\n")
        guard let found = lines.firstIndex(where: { $0.contains(needle) }) else { return [] }
        return enclosingHeads(ofLineAt: found, in: lines)
    }

    static func enclosingHeadsOfEveryLine(containing needle: String, in source: String) -> [[String]] {
        let lines = source.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].contains(needle) }.map { enclosingHeads(ofLineAt: $0, in: lines) }
    }

    /// 상태로 가르는 줄(`if`, `else`, `case`, `switch`, `guard`).
    static func isBranchHead(_ head: String) -> Bool {
        ["if ", "} else", "else ", "case ", "switch ", "guard "].contains { head.hasPrefix($0) }
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }
}
