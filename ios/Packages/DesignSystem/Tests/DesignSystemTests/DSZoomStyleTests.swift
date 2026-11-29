import DesignSystem
import Testing

/// 사진 → 전체 화면 보기의 전환 모양(SEO-210). 동작 줄이기면 확대 대신 흐려짐.
@Suite
struct DSZoomStyleTests {
    @Test("SEO-210 V5 DSZoomStyle.resolved(reduceMotion: true) → .fade. 대조군: reduceMotion: false → .zoom")
    func reduceMotionFades() {
        #expect(DSZoomStyle.resolved(reduceMotion: true) == .fade)

        // 대조군: 줄이기가 꺼져 있으면 확대 전환.
        #expect(DSZoomStyle.resolved(reduceMotion: false) == .zoom)
        #expect(DSZoomStyle.resolved(reduceMotion: false) != DSZoomStyle.resolved(reduceMotion: true))
    }
}
