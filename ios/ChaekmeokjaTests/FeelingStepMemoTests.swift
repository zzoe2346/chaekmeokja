import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 울림 장의 한 줄 감상(쓰지 않아도 되는 칸). 놓은 뒤 보이고, 입력을 마치거나 장을 넘길 때 저장한다.
@MainActor
@Suite
struct FeelingStepMemoTests {
    private typealias Fixtures = FeelingStepFixtures

    @Test(
        "SEO-275 V19 놓기 전 → 한 줄 감상 칸 없음, setMemo를 받지 않음. 놓은 뒤(4) → 칸 보임, \"좋다\"를 써도 PUT 1번 그대로, 입력을 마치면 PUT(4, [], 좋다). 다시 마쳐도 PUT 2번 그대로"
    )
    func memoAfterReleaseSavesOnFinish() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        #expect(model.showsMemo == false)
        model.setMemo("먼저 씀")
        #expect(model.editor?.value.memo == "")

        await model.release(Fixtures.release(4))
        #expect(model.showsMemo)

        model.setMemo("좋다")
        #expect(model.editor?.value.memo == "좋다")
        #expect(harness.server.callCount(.feeling) == 1)

        await model.saveMemo()

        #expect(
            harness.server.feelingCalls == [
                FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: ""),
                FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: "좋다"),
            ])

        await model.saveMemo()
        #expect(harness.server.callCount(.feeling) == 2)
    }

    @Test(
        "SEO-275 V20 hl_2를 3에 놓고 \"오래 남을 말\"을 쓴 채 다음 → PUT(3, [], 오래 남을 말), 둘째 장 hl_3. 대조군: 쓰지 않고 다음 → PUT은 놓을 때 1번뿐",
        .timeLimit(.minutes(1))
    )
    func nextSendsTypedMemo() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        await model.release(Fixtures.release(3))

        model.setMemo("오래 남을 말")
        model.next()
        await harness.server.arrival(.feeling, calls: 2)

        #expect(model.currentItem?.id == "hl_3")
        #expect(harness.server.feelingCalls.last == FeelingCall(id: "hl_2", rating: 3, emotions: [], memo: "오래 남을 말"))

        // 대조군: 쓰지 않으면 넘길 때 보내지 않는다.
        let quiet = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        await quiet.model.release(Fixtures.release(3))
        quiet.model.next()
        await quiet.model.saveMemo()

        #expect(quiet.model.currentItem?.id == "hl_3")
        #expect(quiet.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 3, emotions: [], memo: "")])
    }

    @Test(
        "SEO-275 V21 마지막 장 hl_2를 5에 놓고 \"평생\"을 쓴 채 건너뛰기 → PUT(5, [], 평생), 해보기 제안 .action(se_1) 1번",
        .timeLimit(.minutes(1))
    )
    func skipSendsTypedMemo() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2"])
        let model = harness.model
        await model.release(Fixtures.release(5))

        model.setMemo("평생")
        model.skip()
        await harness.server.arrival(.feeling, calls: 2)

        #expect(harness.server.feelingCalls.last == FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: "평생"))
        #expect(harness.routes.routes == [.action(sessionId: "se_1")])
    }

    @Test(
        "SEO-275 V22 개발 도구가 감상 칸 모양을 focus로 두면 → FeelingMemoStyle.current는 .focus, sheet면 .sheet. 대조군: 값이 없거나 모르는 값이면 .inline"
    )
    func memoStyleFromDevTools() {
        let suite = "FeelingStepMemoTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }

        #expect(FeelingMemoStyle.current(defaults) == .inline)

        defaults.set("focus", forKey: FeelingMemoStyle.defaultsKey)
        #expect(FeelingMemoStyle.current(defaults) == .focus)

        defaults.set("sheet", forKey: FeelingMemoStyle.defaultsKey)
        #expect(FeelingMemoStyle.current(defaults) == .sheet)

        defaults.set("other", forKey: FeelingMemoStyle.defaultsKey)
        #expect(FeelingMemoStyle.current(defaults) == .inline)
    }
}
