import Foundation
import Testing

/// 해보기를 `DataStore`로 옮긴 자리의 소스 규칙(SEO-159).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreActionScreensTests`가 본다.
@Suite
struct DataStoreActionSourceRulesTests {
    /// 아직 해보기를 `DataStore`로 옮기지 않은 화면 파일(`ios/Chaekmeokja/` 기준). 모두 옮겨 비었다.
    private static let notMovedYet: [String] = []

    /// 옮긴 화면 모델. 예외 목록에 없어야 한다.
    private static let moved = [
        "Features/Actions/ActionListModel.swift",
        "Features/ActionDetail/ActionDetailModel.swift",
        "Features/BookDetail/BookDetailModel.swift",
        "Features/HighlightDetail/HighlightDetailModel.swift",
    ]

    /// `ActionsAPI`는 `NoActionsAPI` 안에도 들어 있어 함께 센다.
    private static let oldAPIName = "ActionsAPI"

    @Test(
        "MY-06 Features/ 아래 .swift에 ActionsAPI가 0번(예외 없음). 대조군: 옮긴 4화면이 스캔에 들고 예외에 없음, ActionSuggest 폴더가 스캔에 듦, 같은 세기로 AppModel.swift에서 1번 이상"
    )
    func movedScreensDoNotUseActionsAPI() throws {
        let files = try Self.swiftFiles(under: "Features")

        #expect(Self.notMovedYet.isEmpty)
        // 대조군: 옮긴 화면이 실제로 스캔에 들고, 예외 목록에 없다.
        for path in Self.moved {
            #expect(files.contains(path), "\(path)")
            #expect(!Self.notMovedYet.contains(path), "\(path)")
        }
        // 대조군: 해보기 제안 폴더도 스캔에 든다.
        #expect(files.contains("Features/ActionSuggest/ActionSuggestModel.swift"))
        // 대조군: 같은 세기가 이 글자를 찾는다.
        let appModel = try Self.source("App/AppModel.swift")
        #expect(Self.count(of: Self.oldAPIName, in: appModel) >= 1)

        for path in files where !Self.notMovedYet.contains(path) {
            let text = try Self.source(path)
            #expect(Self.count(of: Self.oldAPIName, in: text) == 0, "\(path)")
        }
    }

    @Test(
        "MY-06 해보기 함수 loadActions·loadAction·updateAction·deleteAction·restoreAction은 DataStore+Actions.swift에 1번 이상, DataStore.swift에는 0번"
    )
    func actionCodeIsInItsOwnFile() throws {
        let core = try Self.source("DataStore/DataStore.swift")
        let actions = try Self.source("DataStore/DataStore+Actions.swift")
        // 대조군: 같은 세기가 DataStore.swift의 글자를 찾는다.
        #expect(Self.count(of: "func clear(", in: core) == 1)
        // `NoActionsAPI`도 이 파일에 두면 `func deleteAction(`·`func restoreAction(`이 두 번 나와 1번 이상으로 본다.
        for function in [
            "func loadActions(", "func loadAction(", "func updateAction(", "func deleteAction(",
            "func restoreAction(",
        ] {
            #expect(Self.count(of: function, in: actions) >= 1, "\(function)")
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
