import Foundation
import Testing

@Suite
struct CountsAndLinesSourceTests {
    @Test("REV-14 V6 ReviewView.swift에 이 페이지의 다른 문장 N개 보기 1번, 이 페이지의 다른 문장 보기 0번")
    func otherSentencesButtonHasUnit() throws {
        let source = try Self.appSource(named: "ReviewView.swift")
        #expect(
            Self.count(of: "\"이 페이지의 다른 문장 \\(photo.otherSentenceCount)개 보기\"", in: source)
                + Self.count(of: "\"이 페이지의 다른 문장 \\(photo.otherSentenceCount)개 더 보기\"", in: source) == 1)
        #expect(Self.count(of: "\"이 페이지의 다른 문장 보기", in: source) == 0)
    }

    @Test("SES-02 V8 ReadingView.swift에 책에 집중해 보세요 1번, 책에 집중하세요 0번")
    func readingHintIsGentle() throws {
        let source = try Self.appSource(named: "ReadingView.swift")
        #expect(Self.count(of: "\"책에 집중해 보세요\"", in: source) == 1)
        #expect(Self.count(of: "\"책에 집중하세요\"", in: source) == 0)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// 앱 소스에서 이름이 `name`인 파일 하나를 읽고, 주석 줄(앞 공백 뒤 `//`)을 뺀다.
    private static func appSource(named name: String) throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let matches = enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        let source = try String(contentsOf: matches[0], encoding: .utf8)
        return source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
