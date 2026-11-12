import Foundation
import Testing

@Suite
struct ActionDetailEditWiringTests {
    private static let viewPath = "Chaekmeokja/Features/ActionDetail/ActionDetailView.swift"

    @Test(
        "MY-08 V6 더 보기 메뉴 안에서 \"해보기 고치기\"가 \"해보기 지우기\"보다 위, 고치기 버튼은 startEditing() / 고치기 시트는 model.isEditing에 묶이고 닫히면 cancelEditing(), 내용은 ActionDetailEditSheet(model: model). 대조군: 지우기 버튼은 isConfirmingDelete = true"
    )
    func menuAndSheetAreWired() throws {
        let view = try Self.codeWithoutComments(Self.viewPath)

        // 더 보기 메뉴 블록 안의 순서
        let menu = try #require(
            Self.block(after: "Menu(\"더 보기\", systemImage: \"ellipsis\")", open: "{", close: "}", in: view),
            "더 보기 메뉴 블록을 찾지 못했다")
        let edit = try #require(menu.range(of: "Button(\"해보기 고치기\""), "메뉴 안에 해보기 고치기가 없다")
        let delete = try #require(menu.range(of: "Button(\"해보기 지우기\""), "메뉴 안에 해보기 지우기가 없다")
        #expect(edit.lowerBound < delete.lowerBound)

        // 고치기 버튼 → startEditing()
        let editLines = Self.lines(containing: "Button(\"해보기 고치기\"", in: view)
        #expect(editLines.count == 1, "해보기 고치기 줄: \(editLines)")
        #expect(editLines.allSatisfy { $0.contains("startEditing()") }, "해보기 고치기 줄: \(editLines)")

        // 고치기 시트: 내용이 ActionDetailEditSheet(model: model)인 .sheet(
        let sheets = Self.sheets(in: view).filter { $0.content.contains("ActionDetailEditSheet(") }
        #expect(sheets.count == 1, "ActionDetailEditSheet를 여는 .sheet( 수: \(sheets.count)")
        if let sheet = sheets.first {
            #expect(sheet.arguments.contains("model.isEditing"), "시트 인자: \(sheet.arguments)")
            let setter = sheet.arguments.range(of: "set:").map { String(sheet.arguments[$0.upperBound...]) }
            #expect(setter?.contains("cancelEditing()") == true, "시트 바인딩 set 쪽: \(setter ?? "없음")")
            #expect(
                sheet.content.trimmingCharacters(in: .whitespacesAndNewlines) == "ActionDetailEditSheet(model: model)",
                "시트 내용: \(sheet.content)")
        }

        // 대조군: 같은 셈이 지우기 버튼의 확인 알림 연결은 찾는다.
        let deleteLines = Self.lines(containing: "Button(\"해보기 지우기\"", in: view)
        #expect(deleteLines.count == 1, "해보기 지우기 줄: \(deleteLines)")
        #expect(deleteLines.allSatisfy { $0.contains("isConfirmingDelete = true") }, "해보기 지우기 줄: \(deleteLines)")
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 소스에서 `//`로 시작하는 줄을 뺀 글.
    private static func codeWithoutComments(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let source = try String(contentsOf: iosRoot.appendingPathComponent(relativePath), encoding: .utf8)
        return source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func lines(containing needle: String, in text: String) -> [String] {
        text.components(separatedBy: .newlines).filter { $0.contains(needle) }
    }

    /// `marker` 뒤 처음 나오는 `open`부터 짝이 맞는 `close`까지의 안쪽 글.
    private static func block(after marker: String, open: Character, close: Character, in text: String) -> String? {
        guard let found = text.range(of: marker) else { return nil }
        return enclosed(from: found.upperBound, open: open, close: close, in: text)?.inner
    }

    /// `start` 뒤 처음 나오는 `open`부터 짝이 맞는 `close`까지. 안쪽 글과 `close` 다음 자리.
    private static func enclosed(
        from start: String.Index, open: Character, close: Character, in text: String
    ) -> (inner: String, end: String.Index)? {
        guard let first = text[start...].firstIndex(of: open) else { return nil }
        var depth = 0
        var index = first
        while index < text.endIndex {
            let character = text[index]
            if character == open { depth += 1 }
            if character == close {
                depth -= 1
                if depth == 0 {
                    return (String(text[text.index(after: first)..<index]), text.index(after: index))
                }
            }
            index = text.index(after: index)
        }
        return nil
    }

    /// 소스의 `.sheet(…) { … }`마다 괄호 안 인자와 뒤 클로저 안 글.
    private static func sheets(in text: String) -> [(arguments: String, content: String)] {
        var result: [(arguments: String, content: String)] = []
        var searchStart = text.startIndex
        while let found = text.range(of: ".sheet(", range: searchStart..<text.endIndex) {
            let parenStart = text.index(before: found.upperBound)
            guard let arguments = enclosed(from: parenStart, open: "(", close: ")", in: text),
                let content = enclosed(from: arguments.end, open: "{", close: "}", in: text)
            else { break }
            result.append((arguments.inner, content.inner))
            searchStart = found.upperBound
        }
        return result
    }
}
