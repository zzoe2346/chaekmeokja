import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// `DataStore`의 문장 감상(SEO-207): 상세로 받은 감상 넣기, 저장 응답으로 고치기, 늦은 응답.
@Suite
@MainActor
struct DataStoreFeelingTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "SEO-207 V22 loadHighlight 응답 feeling(4, [insight], \"메모\") → highlightDetail(id:)?.feeling 그 값. 대조군: feeling null인 hl_2 → nil"
    )
    func loadKeepsFeeling() async throws {
        let feeling = Fixtures.feeling(rating: 4, emotions: [.insight], memo: "메모")
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(id: "hl_1", feeling: feeling),
            Fixtures.detail(id: "hl_2", text: "새는 알에서 나오려고 투쟁한다")
        )
        let store = Fixtures.store(server)

        let loaded = try await store.loadHighlight(id: "hl_1")
        _ = try await store.loadHighlight(id: "hl_2")

        #expect(loaded.feeling == feeling)
        #expect(store.highlightDetail(id: "hl_1")?.feeling == feeling)
        #expect(store.highlightDetail(id: "hl_1")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(store.highlightDetail(id: "hl_2")?.feeling == nil)
        #expect(store.highlightDetail(id: "hl_2")?.text == "새는 알에서 나오려고 투쟁한다")
    }

    @Test(
        "SEO-207 V23 saveHighlightFeeling(hl_1, 3, [awe, resolve], \"다시\") → PUT 1번, highlightDetail(id:)?.feeling 응답 값, GET 더 0번, 글 그대로. 대조군: PUT 실패 → 던지고 feeling 그대로"
    )
    func saveUpdatesFromResponse() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let store = Fixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_1")
        let detailsBefore = server.callCount(.detail)

        let saved = try await store.saveHighlightFeeling(
            id: "hl_1", rating: 3, emotions: [.awe, .resolve], memo: "다시")

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 3, emotions: [.awe, .resolve], memo: "다시")])
        #expect(saved.feeling?.rating == 3)
        let stored = try #require(store.highlightDetail(id: "hl_1")?.feeling)
        #expect(stored.rating == 3)
        #expect(stored.emotions == [.awe, .resolve])
        #expect(stored.memo == "다시")
        #expect(stored == saved.feeling)
        #expect(store.highlightDetail(id: "hl_1")?.text == "작은 습관이 큰 차이를 만든다")
        #expect(server.callCount(.detail) == detailsBefore)

        // 대조군: 실패한 PUT은 아무것도 바꾸지 않는다.
        server.failFeeling(call: 2, Fixtures.serverError)
        await #expect(throws: APIError.self) {
            try await store.saveHighlightFeeling(id: "hl_1", rating: 1, emotions: [], memo: "")
        }
        #expect(store.highlightDetail(id: "hl_1")?.feeling == stored)
    }

    @Test(
        "SEO-207 V24 PUT 전에 시작한 GET이 옛 감상(없음)을 늦게 돌려줌 → PUT 응답 감상(5) 그대로. 대조군: PUT 뒤 시작한 GET → 5",
        .timeLimit(.minutes(1))
    )
    func lateDetailDoesNotOverwriteSavedFeeling() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let store = Fixtures.store(server)
        _ = try await store.loadHighlight(id: "hl_1")
        server.hold(.detail, call: 2)

        let stale = Task { try await store.loadHighlight(id: "hl_1") }
        await server.arrival(.detail, calls: 2)
        _ = try await store.saveHighlightFeeling(id: "hl_1", rating: 5, emotions: [], memo: "")
        #expect(store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)

        server.release(.detail, call: 2)
        _ = try await stale.value

        #expect(store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)

        // 대조군: 저장 뒤 받은 것은 서버 값 그대로.
        _ = try await store.loadHighlight(id: "hl_1")
        #expect(store.highlightDetail(id: "hl_1")?.feeling?.rating == 5)
        #expect(server.callCount(.detail) == 3)
    }
}
