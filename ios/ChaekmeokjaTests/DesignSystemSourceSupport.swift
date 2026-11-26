import Foundation

/// SEO-172 테스트(`DesignSystemAdoptionSourceTests`, `DesignSystemCopySourceTests`)가 같이 쓰는 소스 읽기 도우미.
/// 앱과 DesignSystem 소스를 디스크에서 읽는다(시뮬레이터는 Mac의 파일을 볼 수 있다).
enum DSSource {
    // MARK: - 경로

    static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    static var componentsURL: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Components", isDirectory: true)
    }

    static var galleryURL: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Gallery", isDirectory: true)
    }

    static var appURL: URL {
        iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
    }

    /// `ios/` 기준 경로의 파일 하나.
    static func read(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/Chaekmeokja/Features` 아래에서 이름이 `name`인 파일 하나(주석 뺌, 문자열은 둠).
    static func feature(named name: String) throws -> String? {
        let files = try CopySupport.swiftFiles(under: CopySupport.featuresURL).filter {
            ($0 as NSString).lastPathComponent == name
        }
        guard files.count == 1 else { return nil }
        return code(try String(contentsOf: CopySupport.featuresURL.appendingPathComponent(files[0]), encoding: .utf8))
    }

    // MARK: - 주석·문자열 빼기

    /// 주석(`//`, `///`, 줄 끝 `//`, `/* */`)을 뺀 코드. 문자열 안의 `//`는 주석이 아니다.
    static func code(_ source: String) -> String {
        strip(source, keepStrings: true)
    }

    /// 주석과 문자열 글자를 모두 뺀 코드. 이름이 쓰였는지 셀 때 쓴다.
    static func codeWithoutStrings(_ source: String) -> String {
        strip(source, keepStrings: false)
    }

    private static func strip(_ source: String, keepStrings: Bool) -> String {
        let chars = Array(source)
        var out: [Character] = []
        var index = 0
        func at(_ position: Int, _ text: String) -> Bool {
            let needle = Array(text)
            guard position + needle.count <= chars.count else { return false }
            return Array(chars[position..<position + needle.count]) == needle
        }
        while index < chars.count {
            if at(index, "//") {
                while index < chars.count, chars[index] != "\n" { index += 1 }
            } else if at(index, "/*") {
                index += 2
                while index < chars.count, !at(index, "*/") { index += 1 }
                index += 2
            } else if chars[index] == "\"" {
                let multiline = at(index, "\"\"\"")
                let closing = multiline ? "\"\"\"" : "\""
                let start = index
                index += closing.count
                while index < chars.count, !at(index, closing) {
                    if chars[index] == "\\" { index += 1 }
                    if !multiline, index < chars.count, chars[index] == "\n" { break }
                    index += 1
                }
                index = min(index + closing.count, chars.count)
                if keepStrings {
                    out += chars[start..<index]
                } else {
                    out += ["\"", "\""]
                }
            } else {
                out.append(chars[index])
                index += 1
            }
        }
        return String(out)
    }

    // MARK: - 세기

    static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 정규식이 잡은 수. 정규식이 틀리면 -1(검사가 통과하지 않게).
    static func regexCount(of pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// 앞에 이름 글자가 붙지 않은 `name(` 수(`MySentenceCard(`는 `SentenceCard(`로 세지 않는다).
    static func callCount(of name: String, in text: String) -> Int {
        regexCount(of: #"(?<![A-Za-z0-9_])"# + NSRegularExpression.escapedPattern(for: name) + #"\("#, in: text)
    }

    /// 단어로 쓰인 `name` 수.
    static func wordCount(of name: String, in text: String) -> Int {
        regexCount(
            of: #"(?<![A-Za-z0-9_])"# + NSRegularExpression.escapedPattern(for: name) + #"(?![A-Za-z0-9_])"#, in: text)
    }

    /// `public struct 이름(<…>)?: View` 꼴로 선언된 이름들(주석 뺀 코드에서).
    static func publicViewNames(in source: String) -> [String] {
        let pattern = #"public\s+struct\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?:<[^>{]*>)?\s*:\s*View\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let text = code(source)
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }
}
