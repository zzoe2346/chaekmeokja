import Foundation
import Testing

/// `DataStore` 문서와 코드가 같은 것을 말하는지 보는 글자 규칙(SEO-176).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreSharedScreensTests`가 본다.
@Suite
struct DataStoreDocsSourceTests {
    @Test(
        "SEO-176 ADR 0038 본문에 AppModel이 만든다고 적히고 ChaekmeokjaApp에서 만든다는 글이 0번, README의 0029 줄에 0038 대체 표시 → 문서가 코드와 같음. 대조군: 같은 줄 찾기로 0037 줄에서 0038을 찾음"
    )
    func adrSaysAppModelCreatesDataStore() throws {
        let adr = try Self.repoText("docs/decisions/0038-ios-datastore.md")
        // 대조군: 읽은 파일이 그 ADR이다.
        #expect(Self.count(of: "DataStore", in: adr) >= 1)
        #expect(Self.count(of: "`AppModel`", in: adr) >= 1)
        #expect(Self.count(of: "앱 루트(`ChaekmeokjaApp`)에서 만들", in: adr) == 0)

        let readme = try Self.repoText("docs/decisions/README.md")
        // 대조군: 같은 줄 찾기가 이미 대체 표시가 있는 0037 줄에서 0038을 찾는다.
        let line0037 = try #require(Self.line(startingWith: "| [0037]", in: readme))
        #expect(Self.count(of: "0038", in: line0037) >= 1)

        let line0029 = try #require(Self.line(startingWith: "| [0029]", in: readme))
        #expect(Self.count(of: "0038", in: line0029) >= 1)
    }

    @Test(
        "SEO-176 Features 아래 .swift에 appModel.dataStore가 0번이고 옮긴 네 화면이 Environment(DataStore.self)로 받고 ios.md도 그 길을 적음 → 받는 길이 하나. 대조군: 같은 세기로 ChaekmeokjaApp.swift에서는 1번 이상"
    )
    func dataStoreHasOneWayIn() throws {
        let files = try Self.swiftFiles(under: "Features")
        let receiver = "@Environment(DataStore.self)"
        // 대조군: 고칠 화면이 실제로 스캔에 든다.
        for path in [
            "Features/ActionDetail/ActionDetailView.swift", "Features/BookDetail/BookDetailView.swift",
            "Features/MainTabs/MainTabView.swift", "Features/Session/SessionFlowView.swift",
        ] {
            #expect(files.contains(path), "\(path)")
            #expect(Self.count(of: receiver, in: try Self.appText(path)) >= 1, "\(path)")
        }
        // 대조군: 같은 세기가 내리는 곳에서 이 글자를 찾는다.
        let app = try Self.appText("App/ChaekmeokjaApp.swift")
        #expect(Self.count(of: "appModel.dataStore", in: app) >= 1)

        for path in files {
            #expect(Self.count(of: "appModel.dataStore", in: try Self.appText(path)) == 0, "\(path)")
        }

        let rules = try Self.repoText(".claude/rules/ios.md")
        // 대조군: 읽은 파일이 DataStore를 말하는 iOS 규칙이다.
        #expect(Self.count(of: "DataStore", in: rules) >= 1)
        #expect(Self.count(of: receiver, in: rules) >= 1)
    }

    @Test(
        "SEO-176 앱과 테스트의 .swift와 pbxproj에 루트 모델 타입 이름이 0번 → 죽은 코드가 지워짐. 대조군: 이 파일이 스캔에 들고 같은 세기로 AppModel을 찾음"
    )
    func rootModelIsGone() throws {
        // 이 파일 자신에 그 글자가 생기지 않게 나눠 만든다.
        let deadName = "Root" + "Model"
        let liveName = "App" + "Model"

        let appFiles = try Self.swiftFiles(under: "Chaekmeokja")
        let testFiles = try Self.swiftFiles(under: "ChaekmeokjaTests")
        // 대조군: 앱과 테스트 파일이 스캔에 든다.
        #expect(appFiles.contains("Chaekmeokja/App/AppModel.swift"))
        #expect(testFiles.contains("ChaekmeokjaTests/DataStoreDocsSourceTests.swift"))
        // 대조군: 같은 세기가 살아 있는 타입 이름을 찾는다.
        #expect(Self.count(of: liveName, in: try Self.iosText("Chaekmeokja/App/AppModel.swift")) >= 1)

        #expect(
            !FileManager.default.fileExists(
                atPath: Self.iosRoot.appendingPathComponent(
                    "Chaekmeokja/App/\(deadName).swift"
                ).path))
        for path in appFiles + testFiles {
            #expect(Self.count(of: deadName, in: try Self.iosText(path)) == 0, "\(path)")
        }
        let project = try Self.iosText("Chaekmeokja.xcodeproj/project.pbxproj")
        #expect(Self.count(of: "ChaekmeokjaTests", in: project) >= 1)
        #expect(Self.count(of: deadName, in: project) == 0)
    }

    @Test(
        "SEO-176 SessionRoute.swift와 LibraryModel.swift에서 S10·S11 줄에 아직 없다거나 3단계가 채운다는 주석이 0번 → 있는 화면을 없는 화면으로 적지 않음. 대조군: 같은 찾기가 옛 주석 글에서 1번"
    )
    func sessionCommentsSayScreensExist() throws {
        // 대조군: 같은 찾기가 지울 옛 주석을 잡는다.
        #expect(Self.staleScreenLines(in: "    /// 해보기 제안 자리(S10, ③이 채운다).").count == 1)
        #expect(Self.staleScreenLines(in: "    /// 해보기 줄이 갈 화면(S10)은 아직 없어 아무것도 하지 않는다.").count == 1)

        for path in ["Features/Session/SessionRoute.swift", "Features/Library/LibraryModel.swift"] {
            let text = try Self.appText(path)
            // 대조군: 읽은 파일이 그 화면들을 다룬다.
            #expect(Self.count(of: "S10", in: text) >= 1, "\(path)")
            #expect(Self.staleScreenLines(in: text).isEmpty, "\(path): \(Self.staleScreenLines(in: text))")
        }
    }

    // MARK: - 글자 찾기

    /// 해보기 제안(S10)·완료 요약(S11)을 말하며 아직 없는 화면으로 적은 줄.
    private static func staleScreenLines(in text: String) -> [String] {
        text.components(separatedBy: "\n").filter { line in
            let aboutScreen = ["S10", "S11", "해보기 제안", "완료 요약"].contains { line.contains($0) }
            let saysMissing = ["③", "아직 없"].contains { line.contains($0) }
            return aboutScreen && saysMissing
        }
    }

    private static func line(startingWith prefix: String, in text: String) -> String? {
        text.components(separatedBy: "\n").first { $0.hasPrefix(prefix) }
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    // MARK: - 파일 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var repoRoot: URL {
        iosRoot.deletingLastPathComponent()
    }

    /// 저장소 루트 기준 경로의 파일 글자.
    private static func repoText(_ path: String) throws -> String {
        try String(contentsOf: repoRoot.appendingPathComponent(path), encoding: .utf8)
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
