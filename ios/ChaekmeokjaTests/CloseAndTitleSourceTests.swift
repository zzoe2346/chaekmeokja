import Foundation
import Testing

/// 닫기 버튼의 읽는 이름과 푸시 화면의 작은 제목을 앱 소스로 본다.
@Suite
struct CloseAndTitleSourceTests {
    @Test(
        "IOS-27 V17 Features 소스의 닫기 버튼 → Button(role: .close) 8번(사용자 가이드 IOS-30 뒤 9번), 그 줄부터 3줄 안에 .accessibilityLabel(\"닫기\")가 없는 곳 0번 / BookAddView에 Button(\"닫기\", systemImage: \"xmark\") 0번. 대조군: CaptureView에 .accessibilityLabel(\"닫기\") 1번"
    )
    func closeButtonsHaveLabel() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        var closeCount = 0
        var unlabeled: [String] = []
        for file in files {
            let lines = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
                .components(separatedBy: .newlines)
            for (index, line) in lines.enumerated() where line.contains("Button(role: .close)") {
                closeCount += 1
                let window = lines[index..<min(index + 4, lines.count)].joined(separator: "\n")
                if !window.contains(".accessibilityLabel(\"닫기\")") {
                    unlabeled.append("\(file.lastPathComponent):\(index + 1)")
                }
            }
        }
        #expect(closeCount == 8 || closeCount == 9)  // 9: 2026-11-17-ios-user-guide의 GuideSheet 닫기. 그 스택 머지 뒤 9만 남긴다
        #expect(unlabeled.count == 0, "이름 없는 닫기 버튼: \(unlabeled)")

        let bookAdd = Self.withoutCommentLines(try Self.appSource(named: "BookAddView.swift"))
        #expect(Self.count(of: "Button(\"닫기\", systemImage: \"xmark\")", in: bookAdd) == 0)

        // 대조군: 같은 셈이 촬영 화면의 닫기 이름을 찾는다.
        let capture = Self.withoutCommentLines(try Self.appSource(named: "CaptureView.swift"))
        #expect(Self.count(of: ".accessibilityLabel(\"닫기\")", in: capture) == 1)
    }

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
