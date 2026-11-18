import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 되짚어 보기를 마치고 세션 화면이 닫히면 내 문장 탭이 새 문장을 받는지.
@Suite
@MainActor
struct MySentencesSessionCloseTests {
    private typealias Fixtures = MySentencesFixtures

    @Test(
        "MY-01 V72 문장 0개로 탭을 엶 → 세션에서 문장 3개가 생기고 세션 화면이 닫힘 → GET /highlights·GET /books 다시, 목록 3줄, 머리 \"최근에 남긴 순, 21개\", 빈 상태 없음"
    )
    func reloadsAfterSessionCloses() async throws {
        let api = KeyedHighlightListAPI(fallback: .success(Fixtures.page([])))
        let harness = MySentencesFilterHarness(
            highlightsAPI: api,
            booksAPI: FakeAllBooksAPI(.success(BookPage(items: [], nextCursor: nil)), .success(Fixtures.books))
        )

        await harness.model.onAppear()
        try #require(harness.model.emptyState != nil)

        // 되짚어 보기로 문장이 생김
        api.respond(with: .success(Fixtures.page(Fixtures.highlights(from: 1, count: 3))))

        await harness.model.sessionDidClose()

        #expect(harness.highlightsAPI.calls.count == 2)
        #expect(harness.booksAPI.cursors == [nil, nil])
        #expect(harness.model.rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(harness.model.header == "최근에 남긴 순, 21개")
        #expect(harness.model.emptyState == nil)
    }

    @Test(
        "MY-01 V73 MySentencesView에 presentedSession == nil 변화 처리와 sessionDidClose()가 각각 1번 이상. 대조군: LibraryView도 같은 변화를 듣는다"
    )
    func viewListensForSessionClose() throws {
        let view = try Self.source("Chaekmeokja/Features/MySentences/MySentencesView.swift")
        let library = try Self.source("Chaekmeokja/Features/Library/LibraryView.swift")
        let change = "onChange(of: appModel.presentedSession == nil)"

        #expect(Self.count(of: change, in: view) >= 1)
        #expect(Self.count(of: "sessionDidClose()", in: view) >= 1)

        // 대조군: 서재는 세션 화면이 닫히는 변화를 듣는다.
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
