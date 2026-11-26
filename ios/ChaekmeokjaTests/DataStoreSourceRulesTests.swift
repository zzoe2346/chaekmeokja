import Foundation
import Testing

/// `DataStore`로 옮긴 자리의 소스 규칙(SEO-157).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreSharedScreensTests`가 본다.
@Suite
struct DataStoreSourceRulesTests {
    /// 아직 `DataStore`로 옮기지 않은 화면 파일(`ios/Chaekmeokja/` 기준). 옮기면 여기서 뺀다.
    private static let notMovedYet: [String] = []

    private static let oldAPINames = ["HighlightsAPI", "HighlightDetailAPI", "HighlightEditAPI"]

    @Test(
        "MY-01 Features/ 아래 .swift에 HighlightsAPI·HighlightDetailAPI·HighlightEditAPI가 0번(예외 목록 빼고). 대조군: 옮긴 5화면 모델이 스캔에 들고, 같은 세기로 AppModel.swift에서는 1번 이상"
    )
    func movedScreensDoNotUseOldAPIs() throws {
        let files = try Self.swiftFiles(under: "Features")
        let names = Set(files.map { ($0 as NSString).lastPathComponent })

        // 대조군: 옮긴 화면이 실제로 스캔에 든다.
        for moved in [
            "MySentencesModel.swift", "BookDetailModel.swift", "HighlightDetailModel.swift", "ReviewCardModel.swift",
            "LibraryModel.swift",
        ] {
            #expect(names.contains(moved), "\(moved)")
        }
        // 대조군: 예외 목록의 파일은 있는 파일이다(지운 파일이 예외로 남지 않게).
        for path in Self.notMovedYet {
            #expect(files.contains(path), "\(path)")
        }
        // 대조군: 같은 세기가 이 글자를 찾는다.
        let appModel = try Self.source("App/AppModel.swift")
        #expect(Self.oldAPINames.map { Self.count(of: $0, in: appModel) }.reduce(0, +) >= 1)

        for path in files where !Self.notMovedYet.contains(path) {
            let text = try Self.source(path)
            for name in Self.oldAPINames {
                #expect(Self.count(of: name, in: text) == 0, "\(path): \(name)")
            }
        }
    }

    @Test(
        "MY-01 앱 루트 ChaekmeokjaApp.swift에 .environment(appModel.dataStore)가 1번 이상. 문장 코드는 DataStore+Highlights.swift에 있고 DataStore.swift에는 없음"
    )
    func dataStoreIsInEnvironmentAndSplit() throws {
        let app = try Self.source("App/ChaekmeokjaApp.swift")
        #expect(Self.count(of: ".environment(appModel.dataStore)", in: app) >= 1)

        let core = try Self.source("DataStore/DataStore.swift")
        let highlights = try Self.source("DataStore/DataStore+Highlights.swift")
        #expect(Self.count(of: "@Observable", in: core) >= 1)
        #expect(Self.count(of: "@MainActor", in: core) >= 1)
        for function in [
            "func loadHighlights(", "func loadHighlight(", "func editHighlight(", "func deleteHighlight(",
        ] {
            #expect(Self.count(of: function, in: highlights) == 1, "\(function)")
            #expect(Self.count(of: function, in: core) == 0, "\(function)")
        }
    }

    // MARK: - 소스 읽기

    private static var appRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .appendingPathComponent("Chaekmeokja")
    }

    /// `ios/Chaekmeokja/` 기준 경로의 파일 글자.
    private static func source(_ path: String) throws -> String {
        try String(contentsOf: appRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/Chaekmeokja/<folder>` 아래 모든 `.swift`의 `ios/Chaekmeokja/` 기준 경로.
    private static func swiftFiles(under folder: String) throws -> [String] {
        let root = appRoot.standardizedFileURL.path
        let base = appRoot.appendingPathComponent(folder)
        let enumerator = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        return enumerator.compactMap { item in
            guard let url = item as? URL, url.pathExtension == "swift" else { return nil }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else { return nil }
            return String(path.dropFirst(root.count + 1))
        }
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
