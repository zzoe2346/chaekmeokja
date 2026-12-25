import SwiftUI
import Testing

@testable import DesignSystem

@MainActor
@Suite
struct DSAlertTests {
    @Test("창이 닫히며 화면의 대상이 먼저 비어도 → 보일 대상은 마지막 것 그대로. 대조군: 한 번도 띄우지 않았으면 없음, 새로 띄우면 새 대상")
    func targetSurvivesClosing() {
        var target = DSAlertTarget<String>()
        #expect(target.shown(nil) == nil)
        target.remember("s1")
        target.remember(nil)
        #expect(target.shown(nil) == "s1")
        #expect(target.shown("s2") == "s2")
    }

    @Test("지우기 버튼을 누르면 → 넘겨받은 대상 s1로 한 번 일하고 destructive. 대조군: 취소는 cancel이고 아무 일도 하지 않음")
    func buttonsReceiveTarget() async {
        var deleted: [String] = []
        let delete = DSAlertButton<String>.destructive("지우기") { deleted.append($0) }
        let cancel = DSAlertButton<String>.cancel("취소")
        #expect(delete.role == .destructive)
        #expect(cancel.role == .cancel)
        await cancel.perform("s1")
        #expect(deleted.isEmpty)
        await delete.perform("s1")
        #expect(deleted == ["s1"])
    }
}
