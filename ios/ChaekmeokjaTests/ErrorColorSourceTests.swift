import Foundation
import Testing

@Suite
struct ErrorColorSourceTests {
    @Test(
        "MY-05 V17 Chaekmeokja/Features의 .swift에 .foregroundStyle(.red) 0번, .tint(.red) 0번. 대조군: 같은 셈이 DSColor.warning 1번 이상"
    )
    func featuresUseWarningColor() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "Features 소스 파일을 찾지 못했다")

        var redStyleOffenders: [String] = []
        var redTintOffenders: [String] = []
        var redStyleCount = 0
        var redTintCount = 0
        var warningCount = 0
        for file in files {
            let source = try Self.source(file)
            let redStyles = Self.count(of: ".foregroundStyle(.red)", in: source)
            let redTints = Self.count(of: ".tint(.red)", in: source)
            if redStyles > 0 { redStyleOffenders.append(file.lastPathComponent) }
            if redTints > 0 { redTintOffenders.append(file.lastPathComponent) }
            redStyleCount += redStyles
            redTintCount += redTints
            warningCount += Self.count(of: "DSColor.warning", in: source)
        }

        #expect(redStyleCount == 0, ".foregroundStyle(.red)가 남은 파일: \(redStyleOffenders)")
        #expect(redTintCount == 0, ".tint(.red)가 남은 파일: \(redTintOffenders)")
        // 대조군: 같은 셈이 경고색은 찾는다.
        #expect(warningCount >= 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 아래 `folder`의 `.swift` 파일(아래 폴더 포함).
    private static func swiftFiles(in folder: String) throws -> [URL] {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 파일의 소스 글. 주석 줄은 뺀다.
    private static func source(_ file: URL) throws -> String {
        try String(contentsOf: file, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
