import DesignSystem
import SwiftUI
import Testing

/// 고르기 표시는 빈 원을 늘 두고 채운 체크가 커지며 나타난다(`2026-11-17-ios-review-motion` IOS-32).
/// 크기와 투명도는 `DSCheckMark`의 공개 순수 함수 값으로 본다.
@MainActor
@Suite
struct DSCheckMarkMotionTests {
    @Test(
        "IOS-32 V16 scale(isOn:reduceMotion:)은 (true, false) 1, (false, false) 0.3, (false, true) 1, (true, true) 1이고 opacity(isOn:)은 true 1, false 0"
    )
    func scaleAndOpacity() {
        #expect(DSCheckMark.scale(isOn: true, reduceMotion: false) == 1)
        #expect(DSCheckMark.scale(isOn: false, reduceMotion: false) == 0.3)
        #expect(DSCheckMark.scale(isOn: false, reduceMotion: true) == 1)
        #expect(DSCheckMark.scale(isOn: true, reduceMotion: true) == 1)

        #expect(DSCheckMark.opacity(isOn: true) == 1)
        #expect(DSCheckMark.opacity(isOn: false) == 0)
    }

    @Test(
        "IOS-32 V11 DSCheckMark(isOn: true)는 symbol checkmark.circle.fill, color brand이고 DSCheckMark(isOn: false)는 symbol circle, color controlOff"
    )
    func publicSymbolAndColor() {
        let on = DSCheckMark(isOn: true)
        #expect(on.symbol == "checkmark.circle.fill")
        #expect(on.color == .brand)

        let off = DSCheckMark(isOn: false)
        #expect(off.symbol == "circle")
        #expect(off.color == .controlOff)
    }
}
