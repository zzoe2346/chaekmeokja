import Foundation
import Testing

/// iOS 규칙 파일과 ADR이 `DataStore` 방식을 가리키는지(SEO-161).
@Suite
struct DataStoreRulesDocTests {
    @Test(
        "SEO-161 V9 ios.md \"정한 것\"의 상태 관리·화면 사이 데이터 줄 → 둘 다 ADR 0038, 화면 사이 데이터 줄에 publish·onDataChange 없음, ADR 0037 상태가 \"대체됨\"(예정 아님). 대조군: 최소 iOS 줄은 ADR 0027"
    )
    func rulesPointToDataStoreADR() throws {
        let rules = try String(
            contentsOf: Self.repoRoot.appendingPathComponent(".claude/rules/ios.md"), encoding: .utf8)
        let decided = try Self.section("## 정한 것", in: rules)

        // 대조군: 같은 읽기로 다른 줄의 ADR을 찾는다.
        let minimumIOS = try Self.row("| 최소 iOS |", in: decided)
        #expect(minimumIOS.contains("ADR 0027"))

        let state = try Self.row("| 상태 관리 |", in: decided)
        #expect(state.contains("ADR 0038"), "\(state)")

        let between = try Self.row("| 화면 사이 데이터 |", in: decided)
        #expect(between.contains("ADR 0038"), "\(between)")
        #expect(!between.contains("publish"), "\(between)")
        #expect(!between.contains("onDataChange"), "\(between)")

        let decisions = Self.repoRoot.appendingPathComponent("docs/decisions")
        let names = try FileManager.default.contentsOfDirectory(atPath: decisions.path)
        let adr0037 = names.filter { $0.hasPrefix("0037-") && $0.hasSuffix(".md") }
        try #require(adr0037.count == 1, "\(adr0037)")
        let text = try String(contentsOf: decisions.appendingPathComponent(adr0037[0]), encoding: .utf8)
        let status = text.components(separatedBy: "\n").filter { $0.hasPrefix("- 상태:") }
        try #require(status.count == 1, "\(status)")
        #expect(status[0].contains("대체됨"), "\(status[0])")
        #expect(!status[0].contains("예정"), "\(status[0])")
    }

    // MARK: - 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    /// `heading` 줄부터 다음 `## ` 줄 앞까지.
    private static func section(_ heading: String, in text: String) throws -> [String] {
        let lines = text.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex(of: heading))
        let rest = lines[(start + 1)...]
        let end = rest.firstIndex { $0.hasPrefix("## ") } ?? lines.endIndex
        return Array(lines[(start + 1)..<end])
    }

    /// `prefix`로 시작하는 표 줄 하나.
    private static func row(_ prefix: String, in lines: [String]) throws -> String {
        let rows = lines.filter { $0.hasPrefix(prefix) }
        try #require(rows.count == 1, "\(prefix): \(rows)")
        return rows[0]
    }
}
