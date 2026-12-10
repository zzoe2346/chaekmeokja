import Testing

@testable import DesignSystem

@MainActor
@Suite
struct DSNoticeCenterTests {
    @Test("캡슐 하나가 떠 있을 때 새 캡슐 → 앞 캡슐의 onDismiss 1번, 새 캡슐만 보임")
    func newNoticeReplacesOld() {
        let center = DSNoticeCenter()
        var dismissed: [String] = []

        center.show("서랍에 넣었어요") { dismissed.append("first") }
        center.show("설정을 바꾸지 못했어요", tone: .failure) { dismissed.append("second") }

        #expect(dismissed == ["first"])
        #expect(center.current?.text == "설정을 바꾸지 못했어요")
        #expect(center.current?.tone == .failure)
    }

    @Test("이미 바뀐 캡슐의 닫기 → 아무것도 닫지 않음. 대조군: 떠 있는 캡슐의 닫기 → 비고 onDismiss 1번")
    func staleDismissIsIgnored() {
        let center = DSNoticeCenter()
        var dismissed: [String] = []
        let old = center.show("서랍에 넣었어요") { dismissed.append("first") }
        let now = center.show("독서를 찾지 못했어요") { dismissed.append("second") }

        center.dismiss(old)
        #expect(center.current?.text == "독서를 찾지 못했어요")
        #expect(dismissed == ["first"])

        // 대조군
        center.dismiss(now)
        #expect(center.current == nil)
        #expect(dismissed == ["first", "second"])
    }

    @Test("실패 캡슐 → 경고 아이콘에 4초. 대조군: 확인 캡슐 → 아이콘 없이 2초")
    func toneDecidesIconAndTime() {
        let center = DSNoticeCenter()

        center.show("설정을 바꾸지 못했어요", tone: .failure)
        #expect(center.current?.systemImage == "exclamationmark.circle")
        #expect(DSNoticeTone.failure.autoDismiss == .seconds(4))

        // 대조군
        center.show("서랍에 넣었어요")
        #expect(center.current?.systemImage == nil)
        #expect(DSNoticeTone.done.autoDismiss == .seconds(2))
    }
}
