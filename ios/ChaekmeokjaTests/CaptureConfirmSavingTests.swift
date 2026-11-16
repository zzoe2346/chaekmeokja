import Foundation
import Testing

@testable import Chaekmeokja

/// S06 확인 카드: 저장하는 동안의 위 닫기와 셔터.
@MainActor
@Suite
struct CaptureConfirmSavingTests {
    @Test(
        "CAP-01 V20 저장 중 위 닫기, 쓰기 실패 → 닫기 0번, 확인 카드와 사진 그대로. 대조군: 쓰기 성공 → 닫기 1번",
        .timeLimit(.minutes(1))
    )
    func closeWhileSavingWaitsForSave() async throws {
        // 쓰기 실패
        let failDirectory = UploadQueueDirectory()
        defer { failDirectory.tearDown() }
        let failing = ConfirmCardHarness(directory: failDirectory, scores: [0.8])
        await failing.openAndShoot()
        #expect(failing.model.card == .thumbnail)
        try failing.blockQueueWrites()

        do {
            async let next: Void = failing.model.saveAndNext()
            async let closing: Void = failing.model.close()
            await next
            await closing
        }

        #expect(failing.recorder.closeCount == 0)
        #expect(failing.model.card == .thumbnail)
        #expect(failing.model.cardImage == UploadQueueFixtures.jpeg)

        // 대조군: 쓰기 성공, 저장이 문에 선 동안 위 닫기
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let gate = UploadGate()
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8], confirmGate: gate)
        await harness.openAndShoot()

        do {
            async let next: Void = harness.model.saveAndNext()
            // 저장이 문에 설 때까지 기다린다. 시계로 기다리지 않는다(부하에서 2초를 넘었다).
            await gate.arrival()
            #expect(harness.recorder.confirmedCount == 1)
            async let closing: Void = harness.model.close()
            try? await Task.sleep(for: .milliseconds(100))
            gate.open()
            await next
            await closing
        }

        #expect(harness.recorder.closeCount == 1)
        #expect(await harness.queued().count == 1)
    }

    @Test("CAP-01 V1 저장 중에는 셔터가 꺼짐 → 처리기 호출 그대로. 대조군: 저장이 끝나면 셔터 켜짐", .timeLimit(.minutes(1)))
    func shutterIsOffWhileSaving() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let gate = UploadGate()
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8], confirmGate: gate)
        await harness.openAndShoot()
        #expect(harness.processor.callCount == 1)

        do {
            async let next: Void = harness.model.saveAndNext()
            await gate.arrival()

            #expect(harness.recorder.confirmedCount == 1)
            #expect(harness.model.isShutterEnabled == false)

            await harness.model.shutter(CaptureFixtures.raw)

            #expect(harness.processor.callCount == 1)
            #expect(await harness.queued().count == 1)

            gate.open()
            await next
        }

        // 대조군: 저장이 끝남
        #expect(harness.model.isShutterEnabled)
    }
}
