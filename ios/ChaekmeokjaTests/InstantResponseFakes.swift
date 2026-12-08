import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 누른 순간 반응 테스트(SEO-212)가 쓰는 도우미.

/// `DSMotion.perform` 횟수. `DSMotion.$performObserver.withValue(counter.observer) { … }` 안에서 부른 것만 센다.
/// 작업 지역 값이라 함께 도는 다른 테스트의 움직임은 섞이지 않는다.
final class MotionCounter: Sendable {
    private let value = Mutex(0)

    var count: Int {
        value.withLock { $0 }
    }

    /// `performObserver`에 넣을 것. 불릴 때마다 하나 는다.
    var observer: @Sendable () -> Void {
        { [self] in value.withLock { $0 += 1 } }
    }
}
