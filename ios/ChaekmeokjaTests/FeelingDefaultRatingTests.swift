import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 감상 울림 기본값 "스쳐 감"(SEO-260): 고르지 않아도 울림 1로 보이고 보낸다.
@Suite
@MainActor
struct FeelingDefaultRatingTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "SEO-260 V1 감상 없는 문장에서 스쳐 감(1)을 누름 → PUT 1번 (1, [], \"\"), 서버 울림 1. 대조군: 울림 1로 저장된 문장에서 다시 누름 → PUT 0번"
    )
    func tappingDefaultLevelSavesWhenNoFeeling() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(id: "hl_1"),
            Fixtures.detail(
                id: "hl_2", text: "새는 알에서 나오려고 투쟁한다",
                feeling: Fixtures.feeling(rating: 1, emotions: [], memo: ""))
        )
        let empty = HighlightFeelingHarness(server: server, id: "hl_1")
        await empty.model.onAppear()

        await empty.model.selectRating(1)

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: "")])
        #expect(server.serverFeeling(id: "hl_1")?.rating == 1)

        // 대조군: 이미 울림 1이면 보내지 않는다.
        let saved = HighlightFeelingHarness(server: server, id: "hl_2")
        await saved.model.onAppear()
        await saved.model.selectRating(1)

        #expect(server.callCount(.feeling) == 1)
    }

    @Test(
        "SEO-260 V2 울림 null로 저장된 감상([위로], \"메모\")을 열면 → 울림 1, 감정 결심을 더하면 PUT (1, [위로, 결심], \"메모\"). 대조군: 울림 3을 고르면 PUT 울림 3"
    )
    func nullRatingShowsAndSendsDefault() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(id: "hl_1", feeling: Fixtures.feeling(rating: nil, emotions: [.comfort], memo: "메모")))
        let harness = HighlightFeelingHarness(server: server, id: "hl_1")
        await harness.model.onAppear()

        #expect(harness.model.feelingRating == 1)

        await harness.model.toggleEmotion(.resolve)

        #expect(
            server.feelingCalls == [FeelingCall(id: "hl_1", rating: 1, emotions: [.comfort, .resolve], memo: "메모")])

        // 대조군: 고른 울림은 그대로 보낸다.
        await harness.model.selectRating(3)

        #expect(
            server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 3, emotions: [.comfort, .resolve], memo: "메모"))
    }
}
