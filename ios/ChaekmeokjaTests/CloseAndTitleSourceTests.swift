import Foundation
import Testing

/// 닫기 버튼의 읽는 이름과 푸시 화면의 작은 제목을 앱 소스로 본다.
@Suite
struct CloseAndTitleSourceTests {
    @Test(
        "IOS-28 V18 탭 첫 화면과 푸시 화면의 제목 → ActionListView에 .navigationBarTitleDisplayMode(isRoot ? .automatic : .inline) 1번, MySentencesView에 .navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline) 1번. 대조군: ActionListView에 .tabObject(title: title, isShown: isRoot) 1번"
    )
    func pushedScreensUseInlineTitle() throws {
        let actions = Self.withoutCommentLines(try Self.appSource(named: "ActionListView.swift"))
        let sentences = Self.withoutCommentLines(try Self.appSource(named: "MySentencesView.swift"))

        #expect(
            Self.count(of: ".navigationBarTitleDisplayMode(isRoot ? .automatic : .inline)", in: actions) == 1
        )
        #expect(
            Self.count(of: ".navigationBarTitleDisplayMode(bookId == nil ? .automatic : .inline)", in: sentences)
                == 1
        )

        // 대조군: 같은 셈이 해보기 목록의 탭 제목 줄을 찾는다.
        #expect(Self.count(of: ".tabObject(title: title, isShown: isRoot)", in: actions) == 1)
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

    /// `ios/Chaekmeokja/Features`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja/Features").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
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
