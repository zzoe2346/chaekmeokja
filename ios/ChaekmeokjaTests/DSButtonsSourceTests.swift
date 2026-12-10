import Foundation
import Testing

/// 화면 버튼이 DS 버튼을 쓰는지, 떠 있는 버튼에 큰 글자 상한이 있는지 앱 소스로 본다.
@Suite
struct DSButtonsSourceTests {
    @Test(
        "IOS-25 V10 Features 소스에 .borderedProminent 0번, .glassProminent 0번, .buttonStyle(.bordered) 0번, ConfirmButtonStyle 0번. 대조군: 같은 셈이 .buttonStyle(.glass)를 1번 이상 찾음"
    )
    func noSystemButtonStyles() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        var counts: [String: Int] = [:]
        var offenders: [String: [String]] = [:]
        let needles = [".borderedProminent", ".glassProminent", ".buttonStyle(.bordered)", "ConfirmButtonStyle"]
        let control = ".buttonStyle(.glass)"
        for file in files {
            let source = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
            for needle in needles + [control] {
                let found = Self.count(of: needle, in: source)
                counts[needle, default: 0] += found
                if found > 0 { offenders[needle, default: []].append(file.lastPathComponent) }
            }
        }

        #expect(counts[".borderedProminent", default: 0] == 0, "\(offenders[".borderedProminent", default: []])")
        #expect(counts[".glassProminent", default: 0] == 0, "\(offenders[".glassProminent", default: []])")
        #expect(
            counts[".buttonStyle(.bordered)", default: 0] == 0, "\(offenders[".buttonStyle(.bordered)", default: []])")
        #expect(counts["ConfirmButtonStyle", default: 0] == 0, "\(offenders["ConfirmButtonStyle", default: []])")
        // 대조군: 같은 셈이 원형 아이콘 버튼의 .buttonStyle(.glass)는 찾는다.
        #expect(counts[control, default: 0] >= 1)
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
