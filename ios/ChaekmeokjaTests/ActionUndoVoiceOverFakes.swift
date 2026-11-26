import APIClient
import Foundation

@testable import Chaekmeokja

/// 실행 취소 띠의 VoiceOver 테스트가 쓰는 도우미.

/// 가짜 API, 손으로 미는 시계, 정해 둔 VoiceOver 켜짐·꺼짐을 넘긴 해보기 목록 화면 모델 하나.
/// 날짜 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct ActionUndoVoiceOverHarness {
    let model: ActionListModel
    let actionsAPI: FakeActionsAPI
    let clock: ManualClock

    init(actionsAPI: FakeActionsAPI, voiceOver: Bool) {
        self.actionsAPI = actionsAPI
        let clock = ManualClock()
        self.clock = clock
        let now = ActionListFixtures.now
        self.model = ActionListModel(
            store: DataStore(actionsAPI: actionsAPI),
            bookId: nil,
            now: { now },
            timeZone: ActionListFixtures.seoul,
            clock: clock,
            isVoiceOverRunning: { voiceOver }
        )
    }

    /// 화면 모델이 시계에 `count`번 잠들 때까지 기다린다. 잠들지 않으면 정한 횟수만큼 틈을 준 뒤 끝난다.
    func waitForSleeps(_ count: Int) async {
        var tries = 0
        while clock.sleepCallCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 시계를 민 뒤 깨어난 작업이 돌 틈을 준다. `until`이 참이 되면 곧바로 멈춘다.
    func advance(by duration: Duration, until condition: () -> Bool = { false }) async {
        clock.advance(by: duration)
        var tries = 0
        while !condition(), tries < 200 {
            tries += 1
            await Task.yield()
        }
    }
}
