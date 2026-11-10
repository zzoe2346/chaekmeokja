import Foundation
import Testing

@Suite
struct TabBarKeptTests {
    @Test("IOS-23 V15 앱 소스에 탭 바 숨김 0번, 세션 전체 화면 덮개는 1번")
    func appSourcesKeepTabBar() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        // git grep과 같은 셈: 소스 글자 그대로 찾는다.
        let hideTabBar = "toolbar(.hidden, for: .tabBar)"
        let sessionCover = "fullScreenCover(item: sessionBinding)"

        var hideOffenders: [String] = []
        var hideCount = 0
        var coverCount = 0
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let hides = Self.count(of: hideTabBar, in: source)
            if hides > 0 {
                hideOffenders.append(file.lastPathComponent)
            }
            hideCount += hides
            coverCount += Self.count(of: sessionCover, in: source)
        }

        #expect(hideCount == 0, "탭 바를 숨기는 파일: \(hideOffenders)")
        // 대조군: 같은 셈이 세션 화면 덮개는 정확히 하나 잡는다.
        #expect(coverCount == 1)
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

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
