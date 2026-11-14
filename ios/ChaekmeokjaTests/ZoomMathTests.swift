import CoreGraphics
import Testing

@testable import Chaekmeokja

@Suite
struct ZoomMathTests {
    private let container = CGSize(width: 400, height: 800)

    @Test("QA2-17 세로 사진을 화면에 맞추면 폭이 화면 폭과 같다")
    func fittedSize() {
        let fitted = ZoomMath.fittedSize(image: CGSize(width: 1000, height: 1500), in: container)
        #expect(fitted == CGSize(width: 400, height: 600))
    }

    @Test("QA2-17 배율은 1과 4 사이로 자른다")
    func clampScale() {
        #expect(ZoomMath.clampScale(0.5) == 1)
        #expect(ZoomMath.clampScale(2.5) == 2.5)
        #expect(ZoomMath.clampScale(9) == 4)
    }

    @Test("QA2-17 2배에서 옮김 거리는 사진 가장자리까지만. 대조군: 1배에서는 옮기지 않음")
    func clampOffset() {
        let fitted = CGSize(width: 400, height: 600)
        // 2배: 폭 800 → 좌우 200까지, 높이 1200 → 위아래 200까지
        let moved = ZoomMath.clampOffset(
            CGSize(width: 500, height: -500), scale: 2, fitted: fitted, container: container)
        #expect(moved == CGSize(width: 200, height: -200))

        let inside = ZoomMath.clampOffset(
            CGSize(width: 50, height: 30), scale: 2, fitted: fitted, container: container)
        #expect(inside == CGSize(width: 50, height: 30))

        // 대조군: 1배
        let none = ZoomMath.clampOffset(
            CGSize(width: 50, height: 30), scale: 1, fitted: fitted, container: container)
        #expect(none == .zero)
    }

    @Test("QA2-17 두 번 누른 곳이 가운데 쪽으로 온다")
    func focusOffset() {
        let fitted = CGSize(width: 400, height: 600)
        // 왼쪽 위 (150, 350)을 2배 → (+50, +50) 옮김
        let offset = ZoomMath.offset(
            focusing: CGPoint(x: 150, y: 350), scale: 2, fitted: fitted, container: container)
        #expect(offset == CGSize(width: 50, height: 50))
    }
}
