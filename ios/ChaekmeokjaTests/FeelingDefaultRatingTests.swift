import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 감상 울림에는 기본값이 없다. 문장 상세 감상의 울림은 비워 둘 수 있다. 고르지 않으면 빈 별로 보이고, 다른 칸을 저장해도 울림은 nil로 보낸다.
@Suite
@MainActor
struct FeelingDefaultRatingTests {
    private typealias Fixtures = FeelingFixtures

    @Test(
        "감상 없는 문장에서 한 줄 감상만 쓰고 저장 → PUT (nil, [], \"좋다\"), 서버 울림 nil, 화면 울림 nil. 대조군: 스쳐 감(1)을 누름 → PUT (1, [], \"좋다\")"
    )
    func memoOnlyKeepsRatingEmpty() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail(id: "hl_1"))
        let harness = HighlightFeelingHarness(server: server, id: "hl_1")
        await harness.model.onAppear()

        harness.model.setFeelingMemo("좋다")
        await harness.model.saveFeelingMemo()

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: nil, emotions: [], memo: "좋다")])
        #expect(server.serverFeeling(id: "hl_1")?.rating == nil)
        #expect(harness.model.feelingRating == nil)

        // 대조군: 비어 있는 울림에서 스쳐 감을 누르면 1로 보낸다.
        await harness.model.selectRating(1)

        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: "좋다"))
        #expect(harness.model.feelingRating == 1)
    }

    @Test(
        "울림 null로 저장된 감상([위로], \"메모\")을 열면 → 울림 nil. 울림 3을 고르면 PUT (3, [위로], \"메모\"). 대조군: 울림 1로 저장된 문장에서 1을 다시 누름 → PUT 0번"
    )
    func nullRatingStaysEmptyUntilPicked() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(id: "hl_1", feeling: Fixtures.feeling(rating: nil, emotions: [.comfort], memo: "메모")),
            Fixtures.detail(
                id: "hl_2", text: "새는 알에서 나오려고 투쟁한다",
                feeling: Fixtures.feeling(rating: 1, emotions: [], memo: "")))
        let harness = HighlightFeelingHarness(server: server, id: "hl_1")
        await harness.model.onAppear()

        #expect(harness.model.feelingRating == nil)

        await harness.model.selectRating(3)

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 3, emotions: [.comfort], memo: "메모")])

        // 대조군: 이미 울림 1이면 보내지 않는다.
        let saved = HighlightFeelingHarness(server: server, id: "hl_2")
        await saved.model.onAppear()
        await saved.model.selectRating(1)

        #expect(server.callCount(.feeling) == 1)
    }
}
