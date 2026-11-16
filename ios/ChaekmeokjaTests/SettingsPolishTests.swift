import Foundation
import Testing

@testable import Chaekmeokja

/// 설정(S17)과 계정 지우기(SET-05) 다듬기(`2026-11-16-ios-qa13-polish` 07, 19, 20, 23).
/// 화면 모양은 소스로, 문구 상수는 모델로 본다.
@Suite
struct SettingsPolishTests {
    @Test(
        """
        SET-01 V1 SettingsView.swift·SettingsModel.swift 소스(주석 줄 뺌)에 "복습 알림" 0번, \
        "오늘의 문장 알림 받기" 1번 이상, 칸 머리 "오늘의 문장 알림" 1번 / 권한 띠 \
        "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요". \
        대조군: Chaekmeokja/ 전체 문자열 리터럴에 "복습 알림" 0번
        """
    )
    @MainActor
    func settingsUseTodaySentenceNotificationName() throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        let model = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Settings/SettingsModel.swift")

        #expect(Self.count(of: "복습 알림", in: view) == 0)
        #expect(Self.count(of: "복습 알림", in: model) == 0)

        let viewLiterals = SwiftSourceScan(view).literals
        #expect(viewLiterals.filter { $0 == "오늘의 문장 알림 받기" }.count >= 1)
        #expect(viewLiterals.filter { $0 == "오늘의 문장 알림" }.count == 1)

        #expect(SettingsModel.permissionBannerText == "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요")

        // 대조군: 앱 화면 문구(문자열 리터럴) 어디에도 "복습 알림"이 없다. 코드 이름 reminder·review는 상관없다.
        var found: [String] = []
        var literalCount = 0
        for file in try Self.appSwiftFiles() {
            let source = try Self.sourceWithoutComments(at: file)
            let literals = SwiftSourceScan(source).literals
            literalCount += literals.count
            for literal in literals where literal.contains("복습 알림") {
                found.append("\(file): \(literal)")
            }
        }
        #expect(found == [])
        // 훑기가 리터럴을 실제로 찾는지(대조군이 헛돌지 않는지).
        #expect(literalCount > 100)
    }

    @Test(
        """
        SET-01 V2 SettingsView.swift에 .tint(DSColor.brand) 1번, 그 tint가 List 전체가 아니라 토글 칸에 걸림 \
        (tint가 붙은 식에 Toggle( 전부, .alert( 0번, confirmationDialog 0번, tint 다음 이어지는 수식어에 .alert( 0번)
        """
    )
    func brandTintCoversToggleRowsOnly() throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        let tint = ".tint(DSColor.brand)"
        #expect(Self.count(of: tint, in: view) == 1)

        let scan = SwiftSourceScan(view)
        let expression = try #require(scan.modifiedExpression(at: tint))

        #expect(expression.base != "List", "tint가 걸린 식의 바탕: \(expression.base)")
        #expect(Self.count(of: "Toggle(", in: view) >= 2)
        #expect(Self.count(of: "Toggle(", in: expression.whole) == Self.count(of: "Toggle(", in: view))
        #expect(Self.count(of: ".alert(", in: expression.whole) == 0)
        #expect(Self.count(of: "confirmationDialog", in: expression.whole) == 0)
        #expect(Self.count(of: ".alert(", in: expression.afterModifier) == 0)
    }

    @Test("SET-01 V3 설정 목록에 아래 여백(contentMargins(.bottom 또는 safeAreaPadding(.bottom) 1번 이상")
    func settingsListHasBottomMargin() throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        let margins =
            Self.count(of: "contentMargins(.bottom", in: view) + Self.count(of: "safeAreaPadding(.bottom", in: view)
        #expect(margins >= 1)
    }

    @Test(
        """
        SET-05 V26 DeleteReasonView.swift: "취소"가 .cancellationAction에 1번, "계속"이 safeAreaBar 안 \
        dsPrimary(fullWidth: true), "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요" 1번 / \
        알림 제목 "계정을 지울까요?", 본문 "되돌릴 수 없어요", "지우기" role: .destructive
        """
    )
    @MainActor
    func deleteReasonUsesToolbarCancelAndBottomBar() async throws {
        let view = try Self.sourceWithoutComments(at: "Chaekmeokja/Features/AccountDelete/DeleteReasonView.swift")
        let scan = SwiftSourceScan(view)

        // "취소": 툴바 .cancellationAction에 1번. 그 밖에는 알림의 취소(cancel) 하나만 남는다.
        #expect(Self.count(of: ".cancellationAction", in: view) == 1)
        let cancelItem = try #require(scan.block(after: ".cancellationAction"))
        #expect(Self.count(of: "\"취소\"", in: cancelItem) == 1)
        #expect(Self.count(of: "\"취소\"", in: view) == 2)
        #expect(Self.count(of: "Button(\"취소\", role: .cancel)", in: view) == 1)

        // "계속": 아래 막대(safeAreaBar) 안의 넓은 주 버튼.
        #expect(Self.count(of: ".safeAreaBar(edge: .bottom)", in: view) == 1)
        let bottomBar = try #require(scan.block(after: ".safeAreaBar(edge: .bottom)"))
        #expect(Self.count(of: "\"계속\"", in: bottomBar) == 1)
        #expect(Self.count(of: ".dsPrimary(fullWidth: true)", in: bottomBar) == 1)
        #expect(Self.count(of: "\"계속\"", in: view) == 1)

        // 본문 안내 아래의 한 줄
        #expect(Self.count(of: "바로 로그인이 끊기고, 7일 안에 모든 기록이 지워져요", in: view) == 1)

        // 확인 알림
        #expect(Self.count(of: "\"계정을 지울까요?\"", in: view) == 1)
        #expect(Self.count(of: "Button(\"지우기\", role: .destructive)", in: view) == 1)

        let model = AccountDeleteModel(accountDeleteAPI: FakeAccountDeleteAPI())
        await model.requestDelete()
        #expect(model.isConfirmPresented)
        #expect(model.confirmMessage == "되돌릴 수 없어요")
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

    /// `ios/Chaekmeokja/` 아래 모든 .swift 파일, `ios/` 기준 경로.
    private static func appSwiftFiles() throws -> [String] {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja")
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let rootPath = iosRoot.standardizedFileURL.path + "/"
        let files = enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" }
            .map { $0.standardizedFileURL.path.replacingOccurrences(of: rootPath, with: "") }
            .sorted()
        try #require(!files.isEmpty)
        return files
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}

/// Swift 소스를 한 번 훑어 문자열 리터럴 내용과, 글자마다 코드(리터럴·주석 밖)인지를 낸다.
///
/// - 한 줄 리터럴(`"…"`), 여러 줄 리터럴(`"""…"""`), 이스케이프, `\(…)` 끼워 넣기 안의 리터럴을 안다.
/// - `//`·`/* */` 주석은 코드도 리터럴도 아니다.
/// - 괄호 짝 맞추기는 코드 글자만 센다. 문구 안의 "(선택)" 같은 괄호에 흔들리지 않는다.
private struct SwiftSourceScan {
    /// 수식어가 붙은 식 하나.
    struct ModifiedExpression {
        /// 식의 바탕 이름(`List`, `Section`, `Group` 등).
        let base: String
        /// 바탕부터 이어지는 수식어 끝까지.
        let whole: String
        /// 그 수식어 뒤에 이어지는 수식어들.
        let afterModifier: String
    }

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

    /// 코드 자리에서 `text`가 처음 시작하는 곳.
    func firstCodeIndex(of text: String) -> Int? {
        chars.indices.first { isCode[$0] && starts(with: text, at: $0) }
    }

    /// `text` 다음에 처음 오는 `{ … }` 블록의 안쪽.
    func block(after text: String) -> String? {
        guard let start = firstCodeIndex(of: text) else { return nil }
        var index = start + Array(text).count
        while index < chars.count, !(isCode[index] && chars[index] == "{") { index += 1 }
        guard index < chars.count, let close = matchingClose(of: index) else { return nil }
        return String(chars[(index + 1)..<close])
    }

    /// `modifier`(`.tint(…)` 같은 수식어)가 붙은 식: 바탕 이름부터 이어지는 수식어 끝까지.
    func modifiedExpression(at modifier: String) -> ModifiedExpression? {
        guard let modifierStart = firstCodeIndex(of: modifier) else { return nil }
        guard let start = expressionStart(before: modifierStart) else { return nil }
        let modifierEnd = modifierStart + Array(modifier).count
        let end = chainEnd(from: modifierEnd)
        var nameEnd = start
        while nameEnd < chars.count, isIdentifier(chars[nameEnd]) { nameEnd += 1 }
        return ModifiedExpression(
            base: String(chars[start..<nameEnd]),
            whole: String(chars[start..<end]),
            afterModifier: String(chars[modifierEnd..<end])
        )
    }

    /// 수식어 앞으로 거슬러 올라가 식의 바탕 이름 자리를 찾는다.
    /// `} header: {` 같은 뒤 클로저 이름표와 `.listStyle(…)` 같은 앞 수식어를 넘는다.
    private func expressionStart(before index: Int) -> Int? {
        var cursor = index
        while true {
            guard let previous = previousCode(before: cursor) else { return nil }
            let char = chars[previous]
            if char == "}" || char == ")" {
                guard let open = matchingOpen(of: previous) else { return nil }
                cursor = open
                continue
            }
            if char == ":" {
                // 뒤 클로저 이름표(`} header: {`)만 넘는다.
                guard let labelEnd = previousCode(before: previous), isIdentifier(chars[labelEnd]) else {
                    return nil
                }
                let labelStart = identifierStart(endingAt: labelEnd)
                guard let beforeLabel = previousCode(before: labelStart), chars[beforeLabel] == "}" else {
                    return nil
                }
                cursor = labelStart
                continue
            }
            if isIdentifier(char) {
                let nameStart = identifierStart(endingAt: previous)
                if let beforeName = previousCode(before: nameStart), chars[beforeName] == "." {
                    cursor = beforeName
                    continue
                }
                return nameStart
            }
            return nil
        }
    }

    /// `index`부터 이어지는 수식어(`.name(…) { … } label: { … }`)가 끝나는 자리.
    private func chainEnd(from index: Int) -> Int {
        var end = index
        while let dot = nextCode(from: end), chars[dot] == ".",
            let nameStart = nextCode(from: dot + 1), isIdentifier(chars[nameStart])
        {
            var cursor = nameStart
            while cursor < chars.count, isIdentifier(chars[cursor]) { cursor += 1 }
            if let open = nextCode(from: cursor), chars[open] == "(", let close = matchingClose(of: open) {
                cursor = close + 1
            }
            while let open = nextCode(from: cursor) {
                if chars[open] == "{", let close = matchingClose(of: open) {
                    cursor = close + 1
                    continue
                }
                // 뒤 클로저 이름표: `message: {`
                if isIdentifier(chars[open]) {
                    var labelEnd = open
                    while labelEnd < chars.count, isIdentifier(chars[labelEnd]) { labelEnd += 1 }
                    if let colon = nextCode(from: labelEnd), chars[colon] == ":",
                        let brace = nextCode(from: colon + 1), chars[brace] == "{",
                        let close = matchingClose(of: brace)
                    {
                        cursor = close + 1
                        continue
                    }
                }
                break
            }
            end = cursor
        }
        return end
    }

    private func isIdentifier(_ char: Character) -> Bool {
        char.isLetter || char.isNumber || char == "_"
    }

    private func identifierStart(endingAt index: Int) -> Int {
        var start = index
        while start > 0, isCode[start - 1], isIdentifier(chars[start - 1]) { start -= 1 }
        return start
    }

    /// `index` 앞의, 빈칸이 아닌 코드 글자.
    private func previousCode(before index: Int) -> Int? {
        var cursor = index - 1
        while cursor >= 0 {
            if isCode[cursor], !chars[cursor].isWhitespace { return cursor }
            cursor -= 1
        }
        return nil
    }

    /// `index`부터의, 빈칸이 아닌 첫 코드 글자.
    private func nextCode(from index: Int) -> Int? {
        var cursor = index
        while cursor < chars.count {
            if isCode[cursor], !chars[cursor].isWhitespace { return cursor }
            cursor += 1
        }
        return nil
    }

    private func matchingClose(of open: Int) -> Int? {
        let openChar = chars[open]
        let closeChar: Character = openChar == "{" ? "}" : ")"
        var depth = 0
        var cursor = open
        while cursor < chars.count {
            if isCode[cursor] {
                if chars[cursor] == openChar { depth += 1 }
                if chars[cursor] == closeChar {
                    depth -= 1
                    if depth == 0 { return cursor }
                }
            }
            cursor += 1
        }
        return nil
    }

    private func matchingOpen(of close: Int) -> Int? {
        let closeChar = chars[close]
        let openChar: Character = closeChar == "}" ? "{" : "("
        var depth = 0
        var cursor = close
        while cursor >= 0 {
            if isCode[cursor] {
                if chars[cursor] == closeChar { depth += 1 }
                if chars[cursor] == openChar {
                    depth -= 1
                    if depth == 0 { return cursor }
                }
            }
            cursor -= 1
        }
        return nil
    }
}
