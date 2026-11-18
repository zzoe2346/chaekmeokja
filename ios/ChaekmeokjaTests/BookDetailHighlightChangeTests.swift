import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 상세에서 문장 상세로 가서 문장을 고치거나 지우고 돌아오면 "이 책의 문장"과 개수가 맞는지.
@Suite
@MainActor
struct BookDetailHighlightChangeTests {
    @Test(
        "LIB-04 V32 문장 5개 책, 미리 보기 3줄 → 문장 상세에서 hl_2를 지움 → GET /books/{id}·GET /highlights 다시, 미리 보기에 hl_2 없음, \"문장 4개 모두 보기\""
    )
    func reloadsAfterHighlightDeleted() async throws {
        let before = BookDetailFixtures.highlights(from: 1, count: 3)
        let after = BookDetailFixtures.highlights(from: 1, count: 4).filter { $0.id != "hl_2" }
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(highlightCount: 5)),
                .success(BookDetailFixtures.book(highlightCount: 4))
            ),
            highlightsAPI: FakeBookHighlightsAPI(
                .success(BookDetailFixtures.highlightPage(before)),
                .success(BookDetailFixtures.highlightPage(after))
            )
        )

        await harness.model.onAppear()
        try #require(harness.model.allHighlightsText == "문장 5개 모두 보기")

        await harness.model.highlightDidChange()

        #expect(harness.bookDetailAPI.calls.count == 2)
        #expect(harness.model.highlightRows.map(\.id) == ["hl_1", "hl_3", "hl_4"])
        #expect(harness.model.allHighlightsText == "문장 4개 모두 보기")
    }

    @Test(
        "LIB-04 V33 BookDetailView에 lastHighlightChange 변화 처리와 highlightDidChange()가 각각 1번 이상. 대조군: LibraryView도 같은 알림을 듣는다"
    )
    func viewListensForHighlightChange() throws {
        let view = try Self.source("Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        let library = try Self.source("Chaekmeokja/Features/Library/LibraryView.swift")
        let change = "onChange(of: appModel.lastHighlightChange)"

        #expect(Self.count(of: change, in: view) >= 1)
        #expect(Self.count(of: "highlightDidChange()", in: view) >= 1)

        // 대조군: 서재는 같은 알림을 듣는다.
        #expect(Self.count(of: change, in: library) >= 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 파일 글자.
    private static func source(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
