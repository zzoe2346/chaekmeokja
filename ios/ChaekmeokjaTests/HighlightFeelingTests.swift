import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세 "내 감상" 칸(SEO-207): 울림, 감정 칩, 다시 열기.
@Suite
@MainActor
struct HighlightFeelingTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "SEO-207 V10 감상 없는 문장을 열면 → 울림 1 스쳐 감(기본값, SEO-260), 감정 0개, 한 줄 감상 \"\", PUT 0번"
    )
    func emptyFeelingHasNoDefaults() async throws {
        let harness = HighlightFeelingHarness(server: FeelingFakeHighlightServer(Fixtures.detail()))

        await harness.model.onAppear()

        let model = harness.model
        #expect(model.phase == .loaded)
        #expect(model.feelingRating == 1)
        #expect(model.feelingEmotions == [])
        #expect(model.feelingMemo == "")
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-207 V11 울림 4 고름 → 바로 4, PUT 본문 (4, [], \"\"). 대조군: 다시 1 고름 → 1, PUT (1, [], \"\"), 서버 울림 1",
        .timeLimit(.minutes(1))
    )
    func selectRatingShowsLevelAndSaves() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model
        server.hold(.feeling, call: 1)

        let first = Task { await model.selectRating(4) }
        await server.arrival(.feeling, calls: 1)
        // 응답 전에 화면이 먼저 바뀐다.
        #expect(model.feelingRating == 4)
        server.release(.feeling, call: 1)
        await first.value

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 4, emotions: [], memo: "")])
        #expect(model.feelingRating == 4)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 4)

        await model.selectRating(1)

        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: ""))
        #expect(server.callCount(.feeling) == 2)
        #expect(server.serverFeeling(id: "hl_1")?.rating == 1)
        #expect(!model.isFeelingErrorPresented)
    }

    @Test(
        "SEO-207 V13 서버에 감상(4, [깨달음, 감탄], \"다시 읽고 싶다\")이 있는 문장을 열면 → 울림 4, 감정 [insight, awe], 한 줄 감상 그대로. 대조군: 감상 없는 hl_2 → 1, [], \"\""
    )
    func openShowsSavedFeeling() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(
                id: "hl_1",
                feeling: Fixtures.feeling(rating: 4, emotions: [.insight, .awe], memo: "다시 읽고 싶다")),
            Fixtures.detail(id: "hl_2", text: "새는 알에서 나오려고 투쟁한다")
        )
        let saved = HighlightFeelingHarness(server: server, id: "hl_1")

        await saved.model.onAppear()

        #expect(saved.model.feelingRating == 4)
        #expect(saved.model.feelingEmotions == [.insight, .awe])
        #expect(saved.model.feelingMemo == "다시 읽고 싶다")
        #expect(saved.store.highlightDetail(id: "hl_1")?.feeling?.memo == "다시 읽고 싶다")

        let empty = HighlightFeelingHarness(server: server, id: "hl_2")
        await empty.model.onAppear()

        #expect(empty.model.feelingRating == 1)
        #expect(empty.model.feelingEmotions == [])
        #expect(empty.model.feelingMemo == "")
        #expect(server.detailIDs == ["hl_1", "hl_2"])
        #expect(server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-207 V14 울림 5, 한 줄 감상 \"평생 가져갈 문장\" 저장 뒤 다시 열면 → 같은 DataStore로도, 새 DataStore(GET)로도 5·\"평생 가져갈 문장\". 대조군: 저장 전에 연 화면은 1·[]·\"\""
    )
    func reopenShowsSavedFeeling() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        let before = harness.openFresh()
        await before.onAppear()
        #expect(before.feelingRating == 1)
        #expect(before.feelingEmotions == [])
        #expect(before.feelingMemo == "")

        await harness.model.onAppear()
        await harness.model.selectRating(5)
        harness.model.setFeelingMemo("평생 가져갈 문장")
        await harness.model.saveFeelingMemo()
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 5, emotions: [], memo: "평생 가져갈 문장"))

        // 뒤로 갔다 다시 들어옴(같은 DataStore).
        let again = harness.open()
        await again.onAppear()
        #expect(again.feelingRating == 5)
        #expect(again.feelingMemo == "평생 가져갈 문장")

        // 앱을 다시 켬(새 DataStore, 서버에서 받음).
        let fresh = harness.openFresh()
        await fresh.onAppear()
        #expect(fresh.feelingRating == 5)
        #expect(fresh.feelingMemo == "평생 가져갈 문장")
    }
}
