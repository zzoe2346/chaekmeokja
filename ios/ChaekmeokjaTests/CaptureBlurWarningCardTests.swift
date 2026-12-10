import Foundation
import Testing

@testable import Chaekmeokja

/// S06 촬영 흐림 판정의 모델 동작을 본다.
@MainActor
@Suite
struct CaptureBlurWarningCardTests {
    @Test(
        "CAP-03 V3 흐림 점수 0.29(기준 0.3) → 흐림 카드 / 0.3 → 썸네일 카드"
    )
    func captureUsesWarningCard() async throws {
        // 기준 바로 아래는 흐림 카드, 기준과 같으면 썸네일 카드.
        let blurryDirectory = UploadQueueDirectory()
        defer { blurryDirectory.tearDown() }
        let blurry = CaptureHarness(
            directory: blurryDirectory, scores: [0.29], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await blurry.model.onAppear()
        await blurry.model.shutter(CaptureFixtures.raw)
        #expect(blurry.model.card == .blur)

        let edgeDirectory = UploadQueueDirectory()
        defer { edgeDirectory.tearDown() }
        let edge = CaptureHarness(
            directory: edgeDirectory, scores: [0.3], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await edge.model.onAppear()
        await edge.model.shutter(CaptureFixtures.raw)
        #expect(edge.model.card == .thumbnail)
    }
}
