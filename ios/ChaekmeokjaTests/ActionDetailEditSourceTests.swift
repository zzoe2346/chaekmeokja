import Foundation
import Testing

@Suite
struct ActionDetailEditSourceTests {
    @Test(
        "MY-08 V6 ActionDetailView에 \"탭해서 고치기\"·onTapGesture 0번, 해보기 고치기·지우기 버튼과 더 보기 메뉴 1번씩 / ActionDetailEditSheet에 제목 \"해보기 고치기\", 버리기 확인, 저장 자리 1번씩. 대조군: 지우기 확인 알림 1번"
    )
    func actionDetailUsesMenuAndSheet() throws {
        let view = try Self.source("Chaekmeokja/Features/ActionDetail/ActionDetailView.swift")

        #expect(Self.count(of: "\"탭해서 고치기\"", in: view) == 0)
        #expect(Self.count(of: "onTapGesture", in: view) == 0)
        #expect(Self.count(of: "Button(\"해보기 고치기\"", in: view) == 1)
        #expect(Self.count(of: "Button(\"해보기 지우기\"", in: view) == 1)
        #expect(Self.count(of: "Menu(\"더 보기\", systemImage: \"ellipsis\")", in: view) == 1)

        // 대조군: 같은 셈이 지우기 확인 알림은 찾는다.
        #expect(Self.count(of: "\"이 해보기를 지울까요?\"", in: view) == 1)

        let sheet = try Self.source("Chaekmeokja/Features/ActionDetail/ActionDetailEditSheet.swift")

        #expect(Self.count(of: "navigationTitle(\"해보기 고치기\")", in: sheet) == 1)
        #expect(Self.count(of: "\"고친 내용을 버릴까요?\"", in: sheet) == 1)
        #expect(Self.count(of: ".confirmationAction", in: sheet) == 1)
    }

    @Test(
        "MY-05 V8 BookEditSheet에 safeAreaInset·.dsPrimary() 0번, .confirmationAction 1번 / 세 고치기 시트 각각 interactiveDismissDisabled 1번이고 그 줄에 ||, 취소 툴바 항목에 .disabled( 1번. 대조군: HighlightEditSheet에 .confirmationAction 1번"
    )
    func editSheetsShareFrame() throws {
        let highlightPath = "Chaekmeokja/Features/HighlightDetail/HighlightEditSheet.swift"
        let bookPath = "Chaekmeokja/Features/BookDetail/BookEditSheet.swift"
        let actionPath = "Chaekmeokja/Features/ActionDetail/ActionDetailEditSheet.swift"

        let book = try Self.source(bookPath)
        #expect(Self.count(of: "safeAreaInset", in: book) == 0)
        #expect(Self.count(of: ".dsPrimary()", in: book) == 0)
        #expect(Self.count(of: ".confirmationAction", in: book) == 1)

        // 대조군: 같은 셈이 문장 시트의 저장 자리는 찾는다.
        let highlight = try Self.source(highlightPath)
        #expect(Self.count(of: ".confirmationAction", in: highlight) == 1)

        for path in [highlightPath, bookPath, actionPath] {
            let source = try Self.source(path)

            let dismissLines = source.components(separatedBy: .newlines)
                .filter { $0.contains("interactiveDismissDisabled") }
            #expect(dismissLines.count == 1, "\(path): interactiveDismissDisabled 줄 \(dismissLines)")
            #expect(dismissLines.allSatisfy { $0.contains("||") }, "\(path): \(dismissLines)")

            let cancelItem = Self.cancelToolbarItem(in: source)
            #expect(cancelItem != nil, "\(path): Button(\"취소\"를 찾지 못했다")
            #expect(Self.count(of: ".disabled(", in: cancelItem ?? "") == 1, "\(path): 취소 툴바 항목")
        }
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 소스 글.
    private static func source(_ relativePath: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        let file = iosRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: file, encoding: .utf8)
    }

    /// `Button("취소"`가 든 툴바 항목: 그 앞의 마지막 `ToolbarItem`부터 다음 `ToolbarItem`(없으면 파일 끝)까지.
    private static func cancelToolbarItem(in source: String) -> String? {
        guard let cancel = source.range(of: "Button(\"취소\"") else { return nil }
        let start =
            source.range(of: "ToolbarItem", options: .backwards, range: source.startIndex..<cancel.lowerBound)?
            .lowerBound ?? cancel.lowerBound
        let end =
            source.range(of: "ToolbarItem", range: cancel.upperBound..<source.endIndex)?.lowerBound
            ?? source.endIndex
        return String(source[start..<end])
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
