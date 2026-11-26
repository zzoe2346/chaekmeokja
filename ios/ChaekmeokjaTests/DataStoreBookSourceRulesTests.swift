import Foundation
import Testing

/// 책을 `DataStore`로 옮긴 자리의 소스 규칙(SEO-158).
///
/// 소스 글자 테스트는 연결이 빠져도 통과할 수 있어, 동작은 `DataStoreBookScreensTests`가 본다.
@Suite
struct DataStoreBookSourceRulesTests {
    /// 아직 책을 `DataStore`로 옮기지 않은 화면 파일(`ios/Chaekmeokja/` 기준). 옮기면 여기서 뺀다.
    private static let notMovedYet = [
        "Features/Reading/ReadingModel.swift",
        "Features/Summary/SummaryModel.swift",
    ]

    /// 옮긴 화면 모델. 예외 목록에 없어야 한다.
    private static let moved = [
        "Features/Library/LibraryModel.swift",
        "Features/BookPicker/BookPickerModel.swift",
        "Features/MySentences/MySentencesModel.swift",
        "Features/BookDetail/BookDetailModel.swift",
    ]

    /// `BooksAPI`는 `AllBooksAPI`·`NoBooksAPI` 안에도 들어 있어 셈이 겹친다. 0번 판정에는 상관없다.
    private static let oldAPINames = ["BooksAPI", "AllBooksAPI", "BookDetailAPI", "BookEditAPI"]

    @Test(
        "LIB-01 Features/ 아래 .swift에 BooksAPI·AllBooksAPI·BookDetailAPI·BookEditAPI가 0번(예외: ReadingModel·SummaryModel 둘). 대조군: 옮긴 4화면이 스캔에 들고 예외에 없음, 예외 파일이 있음, 같은 세기로 AppModel.swift에서 1번 이상"
    )
    func movedScreensDoNotUseOldBookAPIs() throws {
        let files = try Self.swiftFiles(under: "Features")

        #expect(Self.notMovedYet == ["Features/Reading/ReadingModel.swift", "Features/Summary/SummaryModel.swift"])
        // 대조군: 옮긴 화면이 실제로 스캔에 들고, 예외 목록에 없다.
        for path in Self.moved {
            #expect(files.contains(path), "\(path)")
            #expect(!Self.notMovedYet.contains(path), "\(path)")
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

    @Test("LIB-01 책 함수 loadBooks·loadBook·updateBook·deleteBook은 DataStore+Books.swift에 1번씩, DataStore.swift에는 0번")
    func bookCodeIsInItsOwnFile() throws {
        let core = try Self.source("DataStore/DataStore.swift")
        let books = try Self.source("DataStore/DataStore+Books.swift")
        // 대조군: 같은 세기가 DataStore.swift의 글자를 찾는다.
        #expect(Self.count(of: "func clear(", in: core) == 1)
        for function in ["func loadBooks(", "func loadBook(", "func updateBook(", "func deleteBook("] {
            #expect(Self.count(of: function, in: books) == 1, "\(function)")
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
