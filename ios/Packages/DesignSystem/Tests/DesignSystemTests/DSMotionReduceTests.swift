import DesignSystem
import SwiftUI
import Testing

/// 동작 줄이기에서 움직임 토큰이 흐려짐(`fade`)으로 바뀌는지 본다.
/// 탭 제목 그림과 함께 지운 `TabObjectsMotionTests`(SEO-211 V3)의 판정을 토큰 전체로 옮겼다(SEO-227).
@Suite
struct DSMotionReduceTests {
    @Test(
        "SEO-227 V10 동작 줄이기 → DSMotion.resolved(press·standard·gentle·튀는 스프링, reduceMotion: true) == DSMotion.fade(지운 SEO-211 V3를 옮김). 대조군: reduceMotion: false면 fade가 아님"
    )
    func reduceMotionResolvesToFade() {
        let bouncy = Animation.spring(duration: 0.42, bounce: 0.38)
        for animation in [DSMotion.press, DSMotion.standard, DSMotion.gentle, bouncy] {
            #expect(DSMotion.resolved(animation, reduceMotion: true) == DSMotion.fade)
            // 대조군: 줄이기가 아니면 받은 곡선을 그대로 쓴다.
            #expect(DSMotion.resolved(animation, reduceMotion: false) != DSMotion.fade)
        }
    }
}
