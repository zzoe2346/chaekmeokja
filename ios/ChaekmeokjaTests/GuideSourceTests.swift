import Foundation
import Testing

/// 서재 ? 버튼과 사용자 가이드 시트를 앱 소스로 본다.
@Suite
struct GuideSourceTests {
    @Test(
        "IOS-30 V9 GuideSheet.swift에 accessibilityReduceMotion 1번 이상, TimelineView(.animation 1번 이상, cornerRadius: 뒤에 숫자 0번. 대조군: 같은 셈으로 DSRadius. 1번 이상"
    )
    func reduceMotionTimelineAndRadiusTokens() throws {
        let guide = Self.withoutCommentLines(try Self.appSource(named: "GuideSheet.swift"))

        #expect(Self.count(of: "accessibilityReduceMotion", in: guide) >= 1)
        #expect(Self.count(of: "TimelineView(.animation", in: guide) >= 1)
        #expect(try Self.matches(of: #"cornerRadius: [0-9]"#, in: guide) == 0)

        // 대조군: 같은 셈이 모서리 토큰을 찾는다.
        #expect(try Self.matches(of: #"DSRadius\."#, in: guide) >= 1)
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

    /// `ios/Chaekmeokja/Features`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja/Features").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 정규식 `pattern`이 `text`에서 맞는 수.
    private static func matches(of pattern: String, in text: String) throws -> Int {
        let regex = try NSRegularExpression(pattern: pattern)
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }
}
