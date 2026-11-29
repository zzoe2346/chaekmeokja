import DesignSystem
import Foundation
import SwiftUI
import Testing

@MainActor
@Suite
struct DSToastUndoTests {
    @Test(
        "SEO-202 V11 DSToastUndo.tap(dismiss:) → 실행 취소 action을 먼저 1번, 그다음 dismiss를 1번 부름"
    )
    func undoRunsActionThenDismiss() {
        var events: [String] = []
        let undo = DSToastUndo(label: "실행 취소") { events.append("undo") }
        undo.tap { events.append("dismiss") }
        #expect(events == ["undo", "dismiss"])
    }

    @Test(
        "SEO-202 V12 DSToastBehavior VoiceOver 꺼짐 → 4초 뒤 저절로 닫음, DSToastTiming.autoDismiss 4초. 대조군: VoiceOver 켜짐 → 저절로 닫지 않음(nil)"
    )
    func autoDismissFollowsVoiceOver() {
        #expect(DSToastTiming.autoDismiss == .seconds(4))
        #expect(DSToastBehavior(voiceOverEnabled: false).autoDismissAfter == .seconds(4))
        #expect(DSToastBehavior(voiceOverEnabled: true).autoDismissAfter == nil)
        #expect(DSToastBehavior(voiceOverEnabled: true) != DSToastBehavior(voiceOverEnabled: false))
    }
}
