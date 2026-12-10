import Foundation
import Testing

@testable import Chaekmeokja

/// 스캔 완료는 사진이 서버에 다 올라갈 때까지 저장 중을 이어 간 뒤 문장 고르기로 간다.
@MainActor
@Suite
struct ScanUploadWaitTests {
    @Test(
        "서랍인 채로 1장 찍고 완료 → 올리기를 기다리는 동안 저장 중이고 문장 고르기로 가지 않는다, 다 올라가면 onDrawerFinished(ses_drawer). 대조군: 기다림 전에는 올리기 기다림 0번",
        .timeLimit(.minutes(1))
    )
    func finishWaitsForUpload() async {
        let harness = ScanHarness()
        defer { harness.tearDown() }
        harness.holdsUpload = true
        harness.model.add(ScanDrawerFixtures.photo())
        #expect(harness.uploadWaits.isEmpty)

        harness.model.captureClosed()
        await harness.uploadWaitArrival()

        #expect(harness.uploadWaits == ["ses_drawer"])
        #expect(harness.model.isSaving)
        #expect(harness.drawerFinished.isEmpty)

        harness.releaseUpload()
        await harness.model.finishTask?.value

        #expect(harness.drawerFinished == ["ses_drawer"])
        #expect(!harness.model.isSaving)
    }
}
