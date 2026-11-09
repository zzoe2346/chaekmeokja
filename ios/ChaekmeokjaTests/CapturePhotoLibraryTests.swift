import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 사진 앱에 저장하지 않기(P-CAP-05).
@MainActor
@Suite
struct CapturePhotoLibraryTests {
    @Test(
        "P-CAP-05 V28 촬영 확정 → 사진 보관함 접근 API 호출 0번(가짜 보관함), Info.plist에 사진 보관함 권한 키 없음. 대조군: NSCameraUsageDescription 있음"
    )
    func confirmedPhotoNeverTouchesPhotoLibrary() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = CaptureHarness(directory: directory, scores: [0.8, 0.1])
        await harness.model.onAppear()

        // 썸네일 카드가 시간이 다 되어 확정
        await harness.model.shutter(CaptureFixtures.raw)
        harness.clock.set(CaptureFixtures.afterShot(2.5))
        await harness.model.tick()
        // 흐림 카드에서 그대로 쓰기로 확정
        await harness.model.shutter(CaptureFixtures.raw)
        await harness.model.useAnyway()

        #expect(await harness.queued().count == 2)
        #expect(harness.library.saveCount == 0)

        let info = Bundle.main.infoDictionary ?? [:]
        #expect(info["NSPhotoLibraryUsageDescription"] == nil)
        #expect(info["NSPhotoLibraryAddUsageDescription"] == nil)

        // 대조군: 카메라 권한 문구는 있다
        let camera = try #require(info["NSCameraUsageDescription"] as? String)
        #expect(!camera.isEmpty)
    }
}
