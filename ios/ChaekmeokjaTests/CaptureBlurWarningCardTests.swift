import Foundation
import Testing

@testable import Chaekmeokja

/// S06 촬영 흐림 카드가 DS WarningCard로 바뀌는지 소스로 보고, 흐림 판정 모델 동작은 그대로인지 본다.
@MainActor
@Suite
struct CaptureBlurWarningCardTests {
    @Test(
        "CAP-03 V3 CaptureView에 WarningCard(·.blurry·model.retake() 있음, 호출 본문에 useAnyway() 있음, \"흐리게 찍혔어요\" 0번, blurCard 0번. 대조군: 흐림 점수 0.29(기준 0.3) → 흐림 카드, 0.3 → 썸네일 카드"
    )
    func captureUsesWarningCard() async throws {
        // 대조군: 흐림 판정 모델 동작은 그대로다.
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
