import Foundation
import Testing

/// 화면 문구 끝 마침표(화면 문구 정리 V18, V20). 소스를 읽어 센다.
@Suite
struct PeriodSourceTests {
    @Test(
        "MY-09 V18 앱과 DesignSystem 소스(Gallery 빼고)의 주석 밖 줄에 한글 뒤 마침표로 끝나는 문자열 0번. 대조군: 같은 셈이 어떻게 할까요?\" 1번, Gallery를 넣으면 1번 이상"
    )
    func noTrailingPeriodInStrings() throws {
        let lines = try Self.scopeLines(includingGallery: false)
        try #require(!lines.isEmpty, "소스 줄을 찾지 못했다")

        let offenders = try lines.filter { try Self.periodMatches(in: $0.line) > 0 }.map { "\($0.file): \($0.line)" }
        #expect(offenders.isEmpty, "한글 뒤 마침표로 끝나는 문자열: \(offenders)")

        // 대조군: 같은 셈이 물음표로 끝나는 문자열은 찾는다. DS 문구가 카탈로그로 옮겨 가(SEO-172) 그 글자는 Gallery 견본에 있다.
        let questions = try Self.scopeLines(includingGallery: true)
            .map { Self.count(of: "어떻게 할까요?\"", in: $0.line) }.reduce(0, +)
        #expect(questions == 1)

        // 대조군: Gallery를 넣으면 찾는다.
        let withGallery = try Self.scopeLines(includingGallery: true)
        let galleryMatches = try withGallery.map { try Self.periodMatches(in: $0.line) }.reduce(0, +)
        #expect(galleryMatches >= 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 `folder`의 `.swift` 파일(아래 폴더 포함).
    private static func swiftFiles(in folder: String) throws -> [URL] {
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 앱 소스에서 이름이 `name`인 파일 하나를 읽고 주석 줄을 뺀다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        let source = try String(contentsOf: matches[0], encoding: .utf8)
        return codeLines(source).joined(separator: "\n")
    }

    /// `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 주석 밖 줄. `includingGallery`가 거짓이면 `Gallery/` 폴더를 뺀다.
    private static func scopeLines(includingGallery: Bool) throws -> [(file: String, line: String)] {
        var files = try swiftFiles(in: "Chaekmeokja") + swiftFiles(in: "Packages/DesignSystem/Sources")
        if !includingGallery {
            files = files.filter { !$0.pathComponents.contains("Gallery") }
        }
        var result: [(file: String, line: String)] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in codeLines(source) {
                result.append((file: file.lastPathComponent, line: line))
            }
        }
        return result
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀 줄들.
    private static func codeLines(_ source: String) -> [String] {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
    }

    /// 한 줄에서 `[가-힣]\."`가 맞는 수.
    private static func periodMatches(in line: String) throws -> Int {
        let pattern = try NSRegularExpression(pattern: "[가-힣]\\.\"")
        return pattern.numberOfMatches(in: line, range: NSRange(line.startIndex..., in: line))
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
