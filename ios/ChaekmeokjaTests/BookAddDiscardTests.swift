import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct BookAddDiscardTests {
    @Test(
        "LIB-03 V14 빈 시트 → isDirty false / 제목 \"  \" → false / 제목 \"a\" → true / 제목 빈 채 저자 \"b\" → true / BookAddView에 \"적은 내용을 버릴까요?\" 1번, interactiveDismissDisabled(model.isDirty) 1번"
    )
    func dirtyWhenTitleOrAuthorHasText() throws {
        let sheet = BookAddModel(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            titleMaxLength: nil,
            authorMaxLength: nil
        )

        #expect(sheet.isDirty == false)

        sheet.title = "  "
        #expect(sheet.isDirty == false)

        sheet.title = "a"
        #expect(sheet.isDirty == true)

        sheet.title = ""
        sheet.author = "b"
        #expect(sheet.isDirty == true)

        let view = try Self.source("Chaekmeokja/Features/Library/BookAddView.swift")
        #expect(Self.count(of: "\"적은 내용을 버릴까요?\"", in: view) == 1)
        #expect(Self.count(of: "interactiveDismissDisabled(model.isDirty)", in: view) == 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 소스 글. 주석 줄은 뺀다.
    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let file = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: file, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
