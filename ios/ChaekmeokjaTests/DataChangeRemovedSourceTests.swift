import Foundation
import Testing

/// 화면 사이 알림을 없애고 모든 화면이 `DataStore`를 쓰는지의 소스 규칙(SEO-161).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreNoRefetchTests`가 본다.
@Suite
struct DataChangeRemovedSourceTests {
    /// 옛 알림의 이름. 앱 소스 어디에도(주석 포함) 없어야 한다.
    /// `DataChange`는 `DataChangeEvent`·`DataChangeListener`·`lastDataChange`·`onDataChange` 안에도 들어 있어
    /// 셈이 겹친다. 그 이름들도 모두 없어야 하니 0번 판정에는 상관없다.
    private static let oldNames = [
        "AppModel.publish", "appModel.publish(", "lastDataChange", "DataChange", "DataChangeEvent", ".onDataChange",
    ]

    /// 화면이 `DataStore`를 거치지 않고 바로 쓰던 API 프로토콜.
    /// `BooksAPI`는 `AllBooksAPI`·`NoBooksAPI` 안에도 들어 있어 셈이 겹친다. 0번 판정에는 상관없다.
    private static let oldAPINames = [
        "HighlightsAPI", "HighlightDetailAPI", "HighlightEditAPI", "BooksAPI", "AllBooksAPI", "BookDetailAPI",
        "BookEditAPI", "ActionsAPI",
    ]

    /// 아직 `DataStore`로 옮기지 않은 화면 파일. 비어 있어야 한다.
    private static let notMovedYet: [String] = []

    @Test(
        "SEO-161 V1 ios/Chaekmeokja/ 아래 모든 .swift(주석 포함)에 AppModel.publish·lastDataChange·DataChange·DataChangeEvent·.onDataChange가 0번, App/DataChangeListener.swift 없음. 대조군: 같은 세기로 DataStore 1번 이상, Features/ 파일이 스캔에 듦"
    )
    func oldDataChangeIsGone() throws {
        let files = try Self.swiftFiles(under: "")

        // 대조군: 스캔에 화면 파일과 AppModel이 든다.
        #expect(files.contains("Features/BookDetail/BookDetailView.swift"))
        #expect(files.contains("Features/HighlightDetail/HighlightDetailModel.swift"))
        #expect(files.contains("App/AppModel.swift"))
        #expect(files.filter { $0.hasPrefix("Features/") }.count >= 10)
        // 대조군: 같은 세기가 글자를 찾는다.
        var dataStoreCount = 0
        for path in files {
            let text = try Self.source(path)
            dataStoreCount += Self.count(of: "DataStore", in: text)
        }
        #expect(dataStoreCount >= 1)

        for path in files {
            let text = try Self.source(path)
            for name in Self.oldNames {
                #expect(Self.count(of: name, in: text) == 0, "\(path): \(name)")
            }
        }
        let appModel = try Self.source("App/AppModel.swift")
        #expect(Self.count(of: "func publish(", in: appModel) == 0)

        // 대조군: 같은 방법으로 있는 파일은 있다고 본다.
        #expect(FileManager.default.fileExists(atPath: Self.appRoot.appendingPathComponent("App/AppModel.swift").path))
        #expect(
            !FileManager.default.fileExists(
                atPath: Self.appRoot.appendingPathComponent("App/DataChangeListener.swift").path))
    }

    @Test(
        "SEO-161 V2 Features/ 아래 .swift에 HighlightsAPI·HighlightDetailAPI·HighlightEditAPI·BooksAPI·AllBooksAPI·BookDetailAPI·BookEditAPI·ActionsAPI가 0번, 예외 목록 비어 있음. 대조군: ReadingModel·SummaryModel이 스캔에 듦, 같은 세기로 AppModel.swift에서 1번 이상"
    )
    func featuresDoNotUseOldAPIs() throws {
        let files = try Self.swiftFiles(under: "Features")

        #expect(Self.notMovedYet.isEmpty)
        // 대조군: 마지막까지 옛 API를 쓰던 두 화면이 스캔에 든다.
        #expect(files.contains("Features/Reading/ReadingModel.swift"))
        #expect(files.contains("Features/Summary/SummaryModel.swift"))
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
