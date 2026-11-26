import Foundation
import Testing

/// 서재를 `DataStore`로 옮긴 자리의 소스와 문서 규칙(SEO-173).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `LibraryDataStoreTests`가 본다.
@Suite
struct LibraryDataStoreSourceTests {
    @Test(
        "SEO-173 LibraryModel.init의 store: DataStore 인자 → 기본값(=) 없음. 대조군: 같은 읽기가 init의 libraryAPI 인자를 찾고, 기본값이 있는 줄은 잡아냄"
    )
    func libraryModelInitHasNoStoreDefault() throws {
        let source = try Self.source("Chaekmeokja/Features/Library/LibraryModel.swift")
        let parameters = try Self.initParameters(in: source)

        // 대조군: init을 찾았다.
        #expect(parameters.filter { $0.contains("libraryAPI: any LibraryAPI") }.count == 1)
        // 대조군: 같은 검사가 기본값을 잡아낸다.
        #expect(Self.hasDefault("        store: DataStore = DataStore()"))

        let store = parameters.filter { $0.contains("store: DataStore") }
        try #require(store.count == 1, "\(store)")
        #expect(!Self.hasDefault(store[0]), "\(store[0])")
    }

    @Test(
        "SEO-173 ADR 0038 → LibraryCache가 적힌 디스크 캐시 줄이 있음. 대조군: 같은 읽기로 ADR 0038 제목 줄에 DataStore"
    )
    func adrMentionsLibraryCache() throws {
        let decisions = Self.repoRoot.appendingPathComponent("docs/decisions")
        let names = try FileManager.default.contentsOfDirectory(atPath: decisions.path)
        let adr = names.filter { $0.hasPrefix("0038-") && $0.hasSuffix(".md") }
        try #require(adr.count == 1, "\(adr)")
        let text = try String(contentsOf: decisions.appendingPathComponent(adr[0]), encoding: .utf8)
        let lines = text.components(separatedBy: "\n")

        // 대조군
        #expect(lines.contains { $0.hasPrefix("# ") && $0.contains("DataStore") })

        let cacheLines = lines.filter { $0.contains("LibraryCache") && $0.contains("디스크") }
        #expect(!cacheLines.isEmpty)
    }

    // MARK: - 읽기

    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .deletingLastPathComponent()  // 저장소 루트
    }

    /// `ios/` 기준 경로의 파일.
    private static func source(_ path: String) throws -> String {
        let url = repoRoot.appendingPathComponent("ios").appendingPathComponent(path)
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// 첫 `    init(` 줄 다음부터 `    ) {` 줄 앞까지의 인자 줄.
    private static func initParameters(in source: String) throws -> [String] {
        let lines = source.components(separatedBy: "\n")
        let start = try #require(lines.firstIndex { $0.hasPrefix("    init(") })
        let rest = lines[(start + 1)...]
        let end = try #require(rest.firstIndex { $0.hasPrefix("    )") })
        return Array(lines[(start + 1)..<end])
    }

    /// 인자 줄에 기본값이 있는지. 타입 뒤의 ` = `로 본다.
    private static func hasDefault(_ line: String) -> Bool {
        line.contains(" = ")
    }
}
