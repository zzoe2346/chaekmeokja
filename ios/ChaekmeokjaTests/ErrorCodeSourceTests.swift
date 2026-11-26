import Foundation
import Testing

/// 에러 코드 글자가 표(`Features/Shared/ErrorText.swift`) 밖에 없는지, 테스트 가짜가 서버에 없는 코드를 쓰지 않는지(SEO-174).
@Suite
struct ErrorCodeSourceTests {
    /// 서버에 없는 옛 코드 글자. 이 파일에 그대로 두지 않으려고 이어 붙인다.
    private static let oldInternalCode = "INTERNAL" + "_ERROR"

    @Test(
        "SEO-174 V13 Features 아래 swift 파일(Shared/ErrorText.swift 빼고)에 서버 코드 28개의 따옴표 문자열 → 0개. 대조군: ErrorText.swift에는 28개가 다 있음"
    )
    func codeStringsOnlyInTable() throws {
        let names = try Self.serverCodeNames()
        try #require(names.count == 28)

        let features = Self.iosRoot.appendingPathComponent("Chaekmeokja/Features")
        let tablePath = "Chaekmeokja/Features/Shared/ErrorText.swift"
        let files = try Self.swiftFiles(under: features)
        try #require(files.count > 20)

        var found: [String] = []
        for file in files where !file.path.hasSuffix(tablePath) {
            let text = try String(contentsOf: file, encoding: .utf8)
            for name in names where text.contains("\"\(name)\"") {
                found.append("\(file.lastPathComponent): \(name)")
            }
        }
        #expect(found == [])

        // 대조군: 표에는 코드마다 서버 글자가 있다.
        let table = try String(contentsOf: Self.iosRoot.appendingPathComponent(tablePath), encoding: .utf8)
        let missing = names.filter { !table.contains("\"\($0)\"") }
        #expect(missing == [])
    }

    @Test(
        "SEO-174 V14 ChaekmeokjaTests와 Packages 아래 Tests의 swift 파일 → 서버에 없는 옛 코드 INTERNAL 뒤 _ERROR 글자 0개. 대조군: 서버 코드 INTERNAL 따옴표 문자열은 1개 이상"
    )
    func noOldInternalCodeInTests() throws {
        var roots = [Self.iosRoot.appendingPathComponent("ChaekmeokjaTests")]
        let packages = Self.iosRoot.appendingPathComponent("Packages")
        for package in try FileManager.default.contentsOfDirectory(at: packages, includingPropertiesForKeys: nil) {
            let tests = package.appendingPathComponent("Tests")
            if FileManager.default.fileExists(atPath: tests.path) {
                roots.append(tests)
            }
        }
        let files = try roots.flatMap { try Self.swiftFiles(under: $0) }
        try #require(files.count > 100)

        var found: [String] = []
        var internalCount = 0
        for file in files {
            let text = try String(contentsOf: file, encoding: .utf8)
            if text.contains(Self.oldInternalCode) {
                found.append(file.lastPathComponent)
            }
            internalCount += text.components(separatedBy: "\"INTERNAL\"").count - 1
        }
        #expect(found == [])

        // 대조군: 가짜들은 서버 코드 INTERNAL을 쓴다.
        #expect(internalCount >= 1)
        #expect(try Self.serverCodeNames().contains("INTERNAL"))
    }

    // MARK: - 파일 읽기

    private static let iosRoot = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()  // ChaekmeokjaTests
        .deletingLastPathComponent()  // ios

    private static func swiftFiles(under root: URL) throws -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            return []
        }
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 서버 `ErrorCode.java`의 상수 이름. `NAME(HttpStatus.` 모양의 줄만 센다.
    private static func serverCodeNames() throws -> [String] {
        let file = iosRoot.deletingLastPathComponent()
            .appendingPathComponent("server/src/main/java/com/chaekmeokja/common/error/ErrorCode.java")
        let text = try String(contentsOf: file, encoding: .utf8)
        let regex = try NSRegularExpression(
            pattern: #"^\s*([A-Z][A-Z0-9_]*)\(HttpStatus\."#, options: [.anchorsMatchLines])
        let range = NSRange(text.startIndex..., in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range(at: 1), in: text).map { String(text[$0]) }
        }
    }
}
