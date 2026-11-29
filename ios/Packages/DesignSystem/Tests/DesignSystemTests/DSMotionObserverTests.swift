import DesignSystem
import SwiftUI
import Synchronization
import Testing

/// `DSMotion.performObserver`가 `perform` 한 번마다 한 번 불리는지(SEO-212).
/// 화면 모델 테스트가 이것으로 "한 번의 상태 바뀜에 움직임 한 번"을 센다.
@MainActor
@Suite
struct DSMotionObserverTests {
    @Test("perform 한 번 → 지켜보는 쪽 1번 / 두 번 → 2번. 대조군: 지켜보는 쪽을 둔 범위 밖에서 부른 perform → 세지 않음")
    func countsEachPerform() {
        let once = PerformCounter()
        DSMotion.$performObserver.withValue(once.observer) {
            DSMotion.perform {}
        }
        #expect(once.count == 1)

        let twice = PerformCounter()
        DSMotion.$performObserver.withValue(twice.observer) {
            DSMotion.perform(DSMotion.press) {}
            DSMotion.perform {}
        }
        #expect(twice.count == 2)

        // 대조군: 범위 밖에서 부름
        DSMotion.perform {}
        DSMotion.perform(DSMotion.press) {}
        #expect(once.count == 1)
        #expect(twice.count == 2)
    }

    @Test("지켜보는 쪽을 둔 채 perform → 넘긴 일의 값을 그대로 돌려준다")
    func keepsBodyResult() {
        let counter = PerformCounter()
        let result = DSMotion.$performObserver.withValue(counter.observer) {
            DSMotion.perform { 7 }
        }
        #expect(result == 7)
        #expect(counter.count == 1)
    }
}

/// 불린 수를 센다.
private final class PerformCounter: Sendable {
    private let value = Mutex(0)

    var count: Int {
        value.withLock { $0 }
    }

    var observer: @Sendable () -> Void {
        { [self] in value.withLock { $0 += 1 } }
    }
}
