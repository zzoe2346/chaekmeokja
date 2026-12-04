import APIClient
import Foundation
import Observation

@testable import Chaekmeokja

// 한 장 결산(WRAP-PROTO) 테스트가 쓰는 도우미.

/// `wrapHapticEvent`가 바뀔 때마다 새 값을 남긴다. 바뀜 알림 뒤 메인 액터에서 읽고 다시 지켜본다.
@MainActor
final class WrapHapticRecorder {
    private(set) var events: [SummaryModel.WrapHapticEvent] = []
    private let model: SummaryModel

    init(_ model: SummaryModel) {
        self.model = model
        observe()
    }

    private func observe() {
        withObservationTracking {
            _ = model.wrapHapticEvent
        } onChange: { [weak self] in
            Task { @MainActor in self?.record() }
        }
    }

    private func record() {
        if let event = model.wrapHapticEvent, events.last != event {
            events.append(event)
        }
        observe()
    }
}
