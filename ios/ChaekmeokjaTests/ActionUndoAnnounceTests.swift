import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionUndoAnnounceTests {
    private typealias Fixtures = ActionListFixtures

    @Test("MY-09 V16 VoiceOver 켜짐에서 두 해보기를 이어 지움 → 띠 글은 같고 bannerSerial은 두 번 늚. 대조군: 지우기 전 bannerSerial 그대로")
    func sameBannerTextBumpsSerial() async throws {
        let api = FakeActionsAPI(
            todo: [.success(Fixtures.page(Fixtures.todos(from: 1, count: 3), todo: 3, done: 0))]
        )
        let harness = ActionUndoVoiceOverHarness(actionsAPI: api, voiceOver: true)
        let start = harness.model.bannerSerial

        await harness.model.appear()

        // 대조군: 지우기 전에는 그대로
        #expect(harness.model.bannerSerial == start)

        await harness.model.delete(id: "act_1")

        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.bannerSerial == start + 1)

        await harness.model.delete(id: "act_2")

        #expect(api.deleteCalls == ["act_1", "act_2"])
        #expect(harness.model.bannerText == "해보기를 지웠어요")
        #expect(harness.model.bannerSerial == start + 2)
    }
}
