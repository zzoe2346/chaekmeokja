import Foundation
import Testing

@Suite
struct HighlightMenuSourceTests {
    @Test("MY-05 V9 앱 소스에 \"AI로 고치기\"·AIFixSheet·startAIFix 0번. 대조군: 같은 셈이 HighlightEditSheet( 1번 이상")
    func appSourcesHaveNoAIFix() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        // git grep과 같은 셈: 소스 글자 그대로 찾는다.
        let aiFixTitle = "\"AI로 고치기\""
        let aiFixSheet = "AIFixSheet"
        let startAIFix = "startAIFix"
        let editSheet = "HighlightEditSheet("

        var offenders: [String] = []
        var aiFixTitleCount = 0
        var aiFixSheetCount = 0
        var startAIFixCount = 0
        var editSheetCount = 0
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let titles = Self.count(of: aiFixTitle, in: source)
            let sheets = Self.count(of: aiFixSheet, in: source)
            let starts = Self.count(of: startAIFix, in: source)
            if titles + sheets + starts > 0 {
                offenders.append(file.lastPathComponent)
            }
            aiFixTitleCount += titles
            aiFixSheetCount += sheets
            startAIFixCount += starts
            editSheetCount += Self.count(of: editSheet, in: source)
        }

        #expect(aiFixTitleCount == 0, "AI로 고치기가 남은 파일: \(offenders)")
        #expect(aiFixSheetCount == 0, "AIFixSheet가 남은 파일: \(offenders)")
        #expect(startAIFixCount == 0, "startAIFix가 남은 파일: \(offenders)")
        // 대조군: 같은 셈이 문장 고치기 시트는 찾는다.
        #expect(editSheetCount >= 1)
    }

    @Test(
        "MY-05 V10 HighlightDetailView에 Button(\"문장 고치기\" 1번, \"직접 고치기\" 0번 / HighlightEditSheet에 navigationTitle(\"문장 고치기\") 1번"
    )
    func editTextLivesInMenuAndSheetTitle() throws {
        let view = try Self.source(of: "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift")
        #expect(Self.count(of: "Button(\"문장 고치기\"", in: view) == 1)
        #expect(Self.count(of: "\"직접 고치기\"", in: view) == 0)

        let sheet = try Self.source(of: "Chaekmeokja/Features/HighlightDetail/HighlightEditSheet.swift")
        #expect(Self.count(of: "navigationTitle(\"문장 고치기\")", in: sheet) == 1)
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

    /// `ios/` 기준 경로의 파일 글자.
    private static func source(of path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
