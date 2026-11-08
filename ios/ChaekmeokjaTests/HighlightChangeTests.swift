import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightChangeTests {
    @Test(
        "MY-05 V37 S12에 줄 3개, .edited(가운데 id, \"새 글\", 200) → 가운데 줄 \"새 글\", 출처 \"…, 200쪽\", GET /highlights 0번 더 / .deleted(가운데 id) → 줄 2개. 대조군: 목록에 없는 id → 줄 그대로"
    )
    func listAppliesChangeWithoutReloading() async throws {
        let harness = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
        )
        await harness.model.onAppear()
        try #require(harness.model.rows.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        let callsBefore = harness.highlightsAPI.callCount

        harness.model.apply(.edited(id: "hl_2", text: "새 글", page: 200))

        let edited = harness.model.rows
        try #require(edited.count == 3)
        #expect(edited.map(\.id) == ["hl_1", "hl_2", "hl_3"])
        #expect(edited[1].text == "새 글")
        #expect(edited[1].source == "아주 작은 습관의 힘, 200쪽")
        #expect(edited[0].text == "문장 1")
        #expect(edited[2].text == "문장 3")
        #expect(harness.highlightsAPI.callCount == callsBefore)

        // 대조군: 목록에 없는 id → 줄 그대로
        harness.model.apply(.edited(id: "hl_99", text: "다른 글", page: 1))
        #expect(harness.model.rows == edited)
        harness.model.apply(.deleted(id: "hl_99"))
        #expect(harness.model.rows == edited)

        harness.model.apply(.deleted(id: "hl_2"))

        #expect(harness.model.rows.count == 2)
        #expect(harness.model.rows.map(\.id) == ["hl_1", "hl_3"])
        #expect(harness.highlightsAPI.callCount == callsBefore)
    }

    @Test("MY-05 V38 서재가 보이는 상태에서 .edited 또는 .deleted → GET /library 1번 더")
    func libraryReloadsOnceOnChange() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.libraryAPI.callCount == 1)

        await harness.model.apply(.edited(id: "hl_9", text: "새 글", page: 200))
        #expect(harness.libraryAPI.callCount == 2)

        await harness.model.apply(.deleted(id: "hl_9"))
        #expect(harness.libraryAPI.callCount == 3)
    }
}
