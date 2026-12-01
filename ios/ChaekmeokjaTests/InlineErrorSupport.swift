import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 실패를 알림창 대신 화면 안 오류로 보이기(SEO-230) 테스트가 같이 쓰는 오류 값, 가짜, 소스 도우미.

enum InlineErrorFixtures {
    static let offline = APIError.network(.notConnectedToInternet)
    static let timedOut = APIError.network(.timedOut)
    static let serverError = APIError.server(status: 500, code: "INTERNAL", message: "잠시 뒤에 다시 해 주세요")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")
    static let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: "사유가 너무 길어요")

    /// 읽는 책 첫 쪽. 첫 책(`bk_1`)만 마지막으로 읽은 책이다.
    static let readingPage = BookPage(
        items: BookPickerFixtures.readingBooks(count: 2, firstLastReadAt: BookPickerFixtures.lastReadAt),
        nextCursor: nil)
}

/// `GET /books` 가짜. 읽는 책은 넣은 결과를 차례로 돌려준다(하나 남으면 계속). 비어 있거나 다 읽은 책이면 500.
final class InlineErrorBooksAPI: BooksAPI, Sendable {
    private struct State {
        var reading: [Result<BookPage, APIError>]
        var readingCalls = 0
    }

    private let state: Mutex<State>

    init(reading: [Result<BookPage, APIError>]) {
        self.state = Mutex(State(reading: reading))
    }

    /// 받은 `GET /books?status=reading` 수.
    var readingCalls: Int {
        state.withLock { $0.readingCalls }
    }

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        let result: Result<BookPage, APIError> = state.withLock { state in
            guard status == .reading else { return .failure(InlineErrorFixtures.serverError) }
            state.readingCalls += 1
            guard !state.reading.isEmpty else { return .failure(InlineErrorFixtures.serverError) }
            return state.reading.count > 1 ? state.reading.removeFirst() : state.reading[0]
        }
        return try result.get()
    }
}

/// 화면 소스를 읽어 배치를 보는 도우미. 글자 세기는 `MovedCopy`를 쓴다.
enum InlineErrorSource {
    static let features = "Chaekmeokja/Features/"

    /// `.alert(` 호출마다 괄호 안 인자(제목, `isPresented` 등).
    static func alertArguments(in source: String) -> [String] {
        arguments(of: ".alert(", in: source)
    }

    /// `call`(예: `.dsToast(`)마다 괄호 안 인자.
    static func arguments(of call: String, in source: String) -> [String] {
        MovedCopy.standaloneRanges(of: call, in: source).map { range in
            let open = source.index(before: range.upperBound)
            let chars = Array(source[open...])
            let close = MovedCopy.closingIndex(chars, from: 0)
            return String(chars[1..<max(close, 1)])
        }
    }

    /// `var <이름>: some View`의 몸(`{`부터 짝 `}`까지). `body`는 뺀다(한 파일에 여럿이라).
    static func viewProperties(in source: String) -> [String: String] {
        let pattern = #"var ([A-Za-z_][A-Za-z0-9_]*): some View"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [:] }
        let range = NSRange(source.startIndex..., in: source)
        var result: [String: String] = [:]
        for match in regex.matches(in: source, range: range) {
            guard let nameRange = Range(match.range(at: 1), in: source) else { continue }
            let name = String(source[nameRange])
            guard name != "body", result[name] == nil else { continue }
            if let block = MovedCopy.block(after: "var \(name): some View", in: source) {
                result[name] = block
            }
        }
        return result
    }

    /// `text` 안에서 같은 파일의 뷰 속성 이름이 나오면 그 이름 뒤에 몸을 붙인다(`header` → `header{…}`). `depth`단까지.
    static func expanded(_ text: String, in source: String, depth: Int = 3) -> String {
        expand(text, properties: viewProperties(in: source), depth: depth)
    }

    private static func expand(_ text: String, properties: [String: String], depth: Int) -> String {
        guard depth > 0 else { return text }
        let chars = Array(text)
        var result = ""
        var index = 0
        while index < chars.count {
            let char = chars[index]
            let previous: Character? = index > 0 ? chars[index - 1] : nil
            let startsName =
                (char.isLetter || char == "_")
                && !(previous.map { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." } ?? false)
            guard startsName else {
                result.append(char)
                index += 1
                continue
            }
            let end = MovedCopy.identifierEnd(chars, from: index)
            let name = String(chars[index..<end])
            result += name
            var next = end
            while next < chars.count, chars[next] == " " { next += 1 }
            let isLabelOrCall = next < chars.count && (chars[next] == ":" || chars[next] == "(")
            if !isLabelOrCall, let body = properties[name] {
                result += expand(body, properties: properties, depth: depth - 1)
            }
            index = end
        }
        return result
    }

    /// `needle`이 든 줄마다, 그 줄이나 감싼 줄(`if let … = model.x`) 중 하나에 `word`가 있는지.
    static func linesContaining(_ needle: String, mention word: String, in source: String) -> [Bool] {
        let lines = source.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].contains(needle) }.map { index in
            let heads = MovedCopy.enclosingHeads(ofLineAt: index, in: lines)
            return lines[index].contains(word) || heads.contains { $0.contains(word) }
        }
    }

    /// `text`에서 `first`가 `second`보다 앞에 처음 나오는지. 둘 중 하나가 없으면 false.
    static func appears(_ first: String, before second: String, in text: String) -> Bool {
        guard let a = text.range(of: first), let b = text.range(of: second) else { return false }
        return a.lowerBound < b.lowerBound
    }

    /// `label`(예: `case .notFound:`) 뒤 처음 나오는 `name(` 식.
    static func firstCall(named name: String, after label: String, in source: String) -> String? {
        guard let range = source.range(of: label) else { return nil }
        return MovedCopy.calls(named: name, in: String(source[range.upperBound...])).first
    }
}
