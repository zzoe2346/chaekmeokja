import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 완료(S11) 숫자 칸의 모양을 소스로 본다. 숫자 칸은 DS `StatLine`으로 옮겨졌다(SEO-232).
@Suite
struct SummaryStatSourceTests {
    @Test(
        "ACT-05 V9 StatLine.swift에 HStackLayout(alignment: .bottom 1번, struct Cell 1번, .lineLimit(1) 1번 이상, .minimumScaleFactor( 1번 이상, SummaryView에 StatLine( 1번 이상, struct SummaryStatView 0번. 대조군: ReadTime.text(seconds: 4560) == \"1시간 16분\""
    )
    func statRowShape() throws {
        let statLine = Self.withoutCommentLines(try Self.designSystemSource(named: "StatLine.swift"))
        #expect(Self.count(of: "HStackLayout(alignment: .bottom", in: statLine) == 1)
        #expect(Self.count(of: "struct Cell", in: statLine) == 1)
        #expect(Self.count(of: ".lineLimit(1)", in: statLine) >= 1)
        #expect(Self.count(of: ".minimumScaleFactor(", in: statLine) >= 1)

        let summary = Self.withoutCommentLines(try Self.appSource(named: "SummaryView.swift"))
        #expect(Self.count(of: "StatLine(", in: summary) >= 1)
        #expect(Self.count(of: "struct SummaryStatView", in: summary) == 0)

        // 대조군: 긴 값의 글자는 지금도 이렇다.
        #expect(ReadTime.text(seconds: 4560) == "1시간 16분")
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/Chaekmeokja/Features`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja/Features", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let matches = enumerator.compactMap { $0 as? URL }.filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
    }

    /// `ios/Packages/DesignSystem/Sources/DesignSystem/Components`의 `name` 파일을 읽는다.
    private static func designSystemSource(named name: String) throws -> String {
        let url = iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Components/\(name)")
        return try String(contentsOf: url, encoding: .utf8)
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
}
