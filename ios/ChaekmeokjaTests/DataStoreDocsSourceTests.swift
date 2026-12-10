import Foundation
import Testing

/// `DataStore` 문서와 코드가 같은 것을 말하는지 보는 글자 규칙(SEO-176).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreSharedScreensTests`가 본다.
@Suite
struct DataStoreDocsSourceTests {
    @Test(
        "SEO-176 Features 아래 .swift에 appModel.dataStore가 0번이고 옮긴 네 화면이 Environment(DataStore.self)로 받고 ios.md도 그 길을 적음 → 받는 길이 하나. 대조군: 같은 세기로 ChaekmeokjaApp.swift에서는 1번 이상"
    )
    func dataStoreHasOneWayIn() throws {
        let files = try Self.swiftFiles(under: "Features")
        // 대조군: 고칠 화면이 실제로 스캔에 든다.
        for path in [
            "Features/BookDetail/BookDetailView.swift",
            "Features/MainTabs/MainTabView.swift", "Features/Session/SessionFlowView.swift",
        ] {
            #expect(files.contains(path), "\(path)")
        }
        // 대조군: 같은 세기가 내리는 곳에서 이 글자를 찾는다.
        let app = try Self.appText("App/ChaekmeokjaApp.swift")
        #expect(Self.count(of: "appModel.dataStore", in: app) >= 1)

        for path in files {
            #expect(Self.count(of: "appModel.dataStore", in: try Self.appText(path)) == 0, "\(path)")
        }
    }

    // MARK: - 글자 찾기

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    // MARK: - 파일 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 기준 경로의 파일 글자.
    private static func iosText(_ path: String) throws -> String {
        try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/Chaekmeokja/` 기준 경로의 파일 글자.
    private static func appText(_ path: String) throws -> String {
        try iosText("Chaekmeokja/" + path)
    }

    /// `ios/Chaekmeokja/Features`처럼 `ios/<folder>` 아래 모든 `.swift`의 경로.
    /// `Features`는 `ios/Chaekmeokja/` 기준, 그 밖(`Chaekmeokja`, `ChaekmeokjaTests`)은 `ios/` 기준이다.
    private static func swiftFiles(under folder: String) throws -> [String] {
        let isFeatures = folder == "Features"
        let rootURL = isFeatures ? iosRoot.appendingPathComponent("Chaekmeokja") : iosRoot
        let root = rootURL.standardizedFileURL.path
        let base = rootURL.appendingPathComponent(folder)
        let enumerator = try #require(FileManager.default.enumerator(at: base, includingPropertiesForKeys: nil))
        return enumerator.compactMap { item in
            guard let url = item as? URL, url.pathExtension == "swift" else { return nil }
            let path = url.standardizedFileURL.path
            guard path.hasPrefix(root + "/") else { return nil }
            return String(path.dropFirst(root.count + 1))
        }
    }
}
