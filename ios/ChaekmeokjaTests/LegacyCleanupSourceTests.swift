import Foundation
import Testing

/// 옛 init과 손 반영 길을 지운 자리의 소스 규칙(SEO-165).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 같은 시나리오의 동작은
/// `HighlightDetailStoreTests`·`LegacyScenarioStoreTests`가 `DataStore` 상태로 본다.
@Suite
struct LegacyCleanupSourceTests {
    @Test(
        "SEO-165 V1 DataStore/LegacyScreenInits.swift → 없음. 대조군: 같은 방법으로 DataStore/DataStore.swift·DataStore+Highlights.swift는 있음"
    )
    func legacyInitsFileIsGone() {
        #expect(!Self.exists("DataStore/LegacyScreenInits.swift"))
        // 대조군: 같은 경로 만들기로 있는 파일은 있다고 본다.
        #expect(Self.exists("DataStore/DataStore.swift"))
        #expect(Self.exists("DataStore/DataStore+Highlights.swift"))
    }

    @Test(
        "SEO-165 V2 ios/Chaekmeokja/ 아래 모든 .swift(주석 포함)에 HighlightChange·highlightDidChange가 0번. 대조군: 스캔에 HighlightDetailModel·BookDetailModel·MySentencesModel·LibraryModel·DataStore+Highlights가 들고, 같은 세기로 HighlightDetail이 1번 이상"
    )
    func highlightChangeNamesAreGone() throws {
        let files = try Self.swiftFiles(under: "")

        // 대조군: 옛 이름을 쓰던 파일이 스캔에 든다.
        for path in [
            "Features/HighlightDetail/HighlightDetailModel.swift",
            "Features/BookDetail/BookDetailModel.swift",
            "Features/MySentences/MySentencesModel.swift",
            "Features/Library/LibraryModel.swift",
            "DataStore/DataStore+Highlights.swift",
        ] {
            #expect(files.contains(path), "\(path)")
        }
        // 대조군: 같은 세기가 글자를 찾는다.
        let detailModel = try Self.source("Features/HighlightDetail/HighlightDetailModel.swift")
        #expect(Self.count(of: "HighlightDetail", in: detailModel) >= 1)

        for path in files {
            let text = try Self.source(path)
            for name in ["HighlightChange", "highlightDidChange"] {
                #expect(Self.count(of: name, in: text) == 0, "\(path): \(name)")
            }
        }
    }

    @Test(
        "SEO-165 V3 MySentencesModel.swift·LibraryModel.swift·DataStore/ 아래 .swift에 func apply( 0번. 대조군: 같은 세기로 SettingsModel.swift에서 func apply( 1번 이상, DataStore/ 스캔에 DataStore.swift·DataStore+Highlights.swift가 듦"
    )
    func applyFunctionsAreGone() throws {
        // 대조군: 같은 세기가 다른 화면의 func apply(를 찾는다.
        let settings = try Self.source("Features/Settings/SettingsModel.swift")
        #expect(Self.count(of: "func apply(", in: settings) >= 1)

        let dataStoreFiles = try Self.swiftFiles(under: "DataStore")
        #expect(dataStoreFiles.contains("DataStore/DataStore.swift"))
        #expect(dataStoreFiles.contains("DataStore/DataStore+Highlights.swift"))

        let paths =
            ["Features/MySentences/MySentencesModel.swift", "Features/Library/LibraryModel.swift"] + dataStoreFiles
        for path in paths {
            let text = try Self.source(path)
            #expect(Self.count(of: "func apply(", in: text) == 0, "\(path)")
        }
    }

    @Test(
        "SEO-165 V5 CopySupport.allowlist → 정확히 (Capture/CaptureModel.swift, 사진을 저장하지 못함), (Library/LibraryView.swift, 컴포넌트 보기) 2개"
    )
    func allowlistHasOnlyNonScreenCopy() {
        #expect(
            CopySupport.allowlist.map { "\($0.file)|\($0.text)" } == [
                "Capture/CaptureModel.swift|사진을 저장하지 못함", "Library/LibraryView.swift|컴포넌트 보기",
            ])
    }

    // MARK: - 소스 읽기

    private static var testsRoot: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent()  // ChaekmeokjaTests
    }

    private static var appRoot: URL {
        testsRoot
            .deletingLastPathComponent()  // ios
            .appendingPathComponent("Chaekmeokja")
    }

    private static func exists(_ path: String) -> Bool {
        FileManager.default.fileExists(atPath: appRoot.appendingPathComponent(path).path)
    }

    /// `ios/Chaekmeokja/` 기준 경로의 파일 글자.
    private static func source(_ path: String) throws -> String {
        try String(contentsOf: appRoot.appendingPathComponent(path), encoding: .utf8)
    }

    /// `ios/Chaekmeokja/<folder>` 아래 모든 `.swift`의 `ios/Chaekmeokja/` 기준 경로. 빈 `folder`는 전체.
    private static func swiftFiles(under folder: String) throws -> [String] {
        let root = appRoot.standardizedFileURL.path
        let base = folder.isEmpty ? appRoot : appRoot.appendingPathComponent(folder)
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
