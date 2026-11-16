import Foundation
import Testing

/// 서재 ? 버튼과 사용자 가이드 시트를 앱 소스로 본다.
@Suite
struct GuideSourceTests {
    @Test(
        "IOS-30 V6 LibraryView에 Label(\"가이드\", systemImage: \"questionmark.circle\") 1번, .symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount) 1번, Button(\"설정\", systemImage: \"gearshape\") 1번, 가이드가 설정보다 앞. Features 소스의 Button(role: .close) 9번, 그 줄부터 3줄 안에 .accessibilityLabel(\"닫기\")가 없는 곳 0번. 대조군: GuideSheet.swift에 .accessibilityLabel(\"닫기\") 1번"
    )
    func questionButtonAndCloseButtons() throws {
        let library = Self.withoutCommentLines(try Self.appSource(named: "LibraryView.swift"))
        let guideLabel = "Label(\"가이드\", systemImage: \"questionmark.circle\")"
        let settingsButton = "Button(\"설정\", systemImage: \"gearshape\")"

        #expect(Self.count(of: guideLabel, in: library) == 1)
        #expect(
            Self.count(of: ".symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)", in: library)
                == 1
        )
        #expect(Self.count(of: settingsButton, in: library) == 1)
        let guideAt = try #require(library.range(of: guideLabel)).lowerBound
        let settingsAt = try #require(library.range(of: settingsButton)).lowerBound
        #expect(guideAt < settingsAt)

        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")
        var closeCount = 0
        var unlabeled: [String] = []
        for file in files {
            let lines = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
                .components(separatedBy: .newlines)
            for (index, line) in lines.enumerated() where line.contains("Button(role: .close)") {
                closeCount += 1
                let window = lines[index..<min(index + 4, lines.count)].joined(separator: "\n")
                if !window.contains(".accessibilityLabel(\"닫기\")") {
                    unlabeled.append("\(file.lastPathComponent):\(index + 1)")
                }
            }
        }
        #expect(closeCount == 9)
        #expect(unlabeled.count == 0, "이름 없는 닫기 버튼: \(unlabeled)")

        // 대조군: 같은 셈이 가이드 시트의 닫기 이름을 찾는다.
        let guide = Self.withoutCommentLines(try Self.appSource(named: "GuideSheet.swift"))
        #expect(Self.count(of: ".accessibilityLabel(\"닫기\")", in: guide) == 1)
    }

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

    @Test(
        "IOS-30 V10 GuideSheet.swift의 점 읽는 이름 \"4장 중 \\( 1번, 그림 판 .accessibilityHidden(true) 1번 이상"
    )
    func dotsLabelAndHiddenIllustration() throws {
        let guide = Self.withoutCommentLines(try Self.appSource(named: "GuideSheet.swift"))

        #expect(Self.count(of: "\"4장 중 \\(", in: guide) == 1)
        #expect(Self.count(of: ".accessibilityHidden(true)", in: guide) >= 1)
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
