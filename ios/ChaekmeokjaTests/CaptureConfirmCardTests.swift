import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// S06 확인 카드: 완료, 다음 쪽, 다시 찍기, 위 닫기, 다시 찍기 모드, 막힌 셔터와 중복.
@MainActor
@Suite
struct CaptureConfirmCardTests {
    // MARK: 확인 카드 (CAP-01·02)

    @Test(
        "CAP-01 V1 셔터, 흐림 점수 0.8, blurWarnBelow 0.3 → 확인 카드, 셔터 꺼짐. 셔터 한 번 더 → 처리기 1번, 큐 0장, 점수 0.8 그대로. 대조군: 카드 전 셔터 켜짐. 경계: 0.3 → 확인 카드"
    )
    func confirmCardBlocksShutter() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, scores: [0.8, 0.9], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await harness.model.onAppear()

        // 대조군: 카드 전
        #expect(harness.model.isShutterEnabled)

        await harness.model.shutter(CaptureFixtures.raw)

        #expect(harness.model.card == .thumbnail)
        #expect(harness.model.cardImage == UploadQueueFixtures.jpeg)
        #expect(harness.model.isShutterEnabled == false)

        // 셔터 한 번 더 → 아무 일 없음
        await harness.model.shutter(CaptureFixtures.raw)

        #expect(harness.processor.callCount == 1)
        #expect(await harness.queued().isEmpty)
        #expect(harness.model.cardBlurScore == 0.8)
        #expect(harness.model.card == .thumbnail)

        // 경계: 0.3
        let edgeDirectory = UploadQueueDirectory()
        defer { edgeDirectory.tearDown() }
        let edge = ConfirmCardHarness(
            directory: edgeDirectory, scores: [0.3], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await edge.openAndShoot()

        #expect(edge.model.card == .thumbnail)
        #expect(edge.model.isShutterEnabled == false)
    }

    @Test(
        "CAP-01 V2 확인 카드에서 시계 10초, 600초 → 큐 0장, 카드 그대로, 닫기 0번. 완료 → 큐 1장(captured, blurScore 0.8), 닫기 1번, onConfirmed 1번"
    )
    func confirmCardWaitsForChoice() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()
        #expect(harness.model.card == .thumbnail)

        harness.clock.set(CaptureFixtures.afterShot(10))

        #expect(await harness.queued().isEmpty)
        #expect(harness.model.card == .thumbnail)
        #expect(harness.recorder.closeCount == 0)

        harness.clock.set(CaptureFixtures.afterShot(600))

        #expect(await harness.queued().isEmpty)
        #expect(harness.model.card == .thumbnail)
        #expect(harness.recorder.closeCount == 0)

        await harness.model.saveAndFinish()

        let queued = await harness.queued()
        #expect(queued.count == 1)
        #expect(queued.first?.state == .captured)
        #expect(queued.first?.blurScore == 0.8)
        #expect(harness.recorder.closeCount == 1)
        #expect(harness.recorder.confirmedCount == 1)
    }

    @Test(
        "CAP-01 V3 다음 쪽 → 큐 1장, 닫기 0번, 카드 없음, 셔터 켜짐, savedHere 1. 다시 셔터·다음 쪽 → 큐 2장, shotOrder 다름. 대조군: 완료 → 닫기 1번"
    )
    func nextPageStaysOnCamera() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()

        await harness.model.saveAndNext()

        #expect(await harness.queued().count == 1)
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.card == nil)
        #expect(harness.model.isShutterEnabled)
        #expect(harness.model.savedHere == 1)

        await harness.model.shutter(CaptureFixtures.raw)
        #expect(harness.model.card == .thumbnail)
        await harness.model.saveAndNext()

        let queued = await harness.queued()
        #expect(queued.count == 2)
        #expect(Set(queued.map(\.shotOrder)).count == 2)
        #expect(harness.recorder.closeCount == 0)

        // 대조군: 완료
        await harness.model.shutter(CaptureFixtures.raw)
        await harness.model.saveAndFinish()

        #expect(await harness.queued().count == 3)
        #expect(harness.recorder.closeCount == 1)
    }

    @Test(
        "CAP-02 V4 확인 카드에서 다시 찍기 → 큐 0장, 사진 파일 없음, 업로드 깨우기 0번, 닫기 0번, 카드 없음, 셔터 켜짐, savedHere 0"
    )
    func retakeDiscardsPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()
        #expect(harness.model.card == .thumbnail)

        harness.model.retake()

        #expect(await harness.queued().isEmpty)
        #expect(CaptureFixtures.hasAnyPhotoFile(under: directory.url) == false)
        #expect(harness.recorder.triggerCount == 0)
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.card == nil)
        #expect(harness.model.isShutterEnabled)
        #expect(harness.model.savedHere == 0)
    }

    @Test("CAP-02 V5 다시 찍기 뒤 셔터, 다음 쪽 → 큐 1장, blurScore가 두 번째 사진의 점수 0.9(첫 사진 0.8)")
    func retakeThenNextKeepsSecondPhoto() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8, 0.9])
        await harness.openAndShoot()
        #expect(harness.model.cardBlurScore == 0.8)

        harness.model.retake()
        await harness.model.shutter(CaptureFixtures.raw)
        await harness.model.saveAndNext()

        let queued = await harness.queued()
        #expect(queued.count == 1)
        #expect(queued.first?.blurScore == 0.9)
    }

    @Test(
        "CAP-01 V6 완료를 기다리지 않고 두 번 → 큐 1장, 닫기 1번. 다음 쪽 두 번 → 큐 1장. 대조군: 두 번째 셔터 뒤 다음 쪽 → 큐 2장"
    )
    func doubleTapSavesOnce() async throws {
        // 완료 두 번
        let finishDirectory = UploadQueueDirectory()
        defer { finishDirectory.tearDown() }
        let finishGate = UploadGate()
        let finish = ConfirmCardHarness(directory: finishDirectory, scores: [0.8], confirmGate: finishGate)
        await finish.openAndShoot()

        do {
            async let first: Void = finish.model.saveAndFinish()
            async let second: Void = finish.model.saveAndFinish()
            await holdThenOpen(finishGate, recorder: finish.recorder)
            await first
            await second
        }

        #expect(await finish.queued().count == 1)
        #expect(finish.recorder.closeCount == 1)

        // 다음 쪽 두 번
        let nextDirectory = UploadQueueDirectory()
        defer { nextDirectory.tearDown() }
        let nextGate = UploadGate()
        let next = ConfirmCardHarness(directory: nextDirectory, scores: [0.8], confirmGate: nextGate)
        await next.openAndShoot()

        do {
            async let first: Void = next.model.saveAndNext()
            async let second: Void = next.model.saveAndNext()
            await holdThenOpen(nextGate, recorder: next.recorder)
            await first
            await second
        }

        #expect(await next.queued().count == 1)
        #expect(next.recorder.closeCount == 0)

        // 대조군: 두 번째 셔터 뒤 다음 쪽
        await next.model.shutter(CaptureFixtures.raw)
        await next.model.saveAndNext()

        #expect(await next.queued().count == 2)
    }

    @Test(
        "CAP-01 V7 쓰기 실패 큐에서 완료 → 큐 0장, 카드와 사진 그대로, \"사진을 저장하지 못했어요\", 닫기 0번, savedHere 0. 대조군: 쓰기 성공 → 큐 1장, 닫기 1번"
    )
    func saveFailureKeepsCard() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()
        try harness.blockQueueWrites()

        await harness.model.saveAndFinish()

        #expect(await harness.queued().isEmpty)
        #expect(harness.model.card == .thumbnail)
        #expect(harness.model.cardImage == UploadQueueFixtures.jpeg)
        #expect((["사진을 저장하지 못했어요", "사진을 저장하지 못했어요. 다시 해 주세요"] as [String?]).contains(harness.model.message))
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.savedHere == 0)

        // 대조군: 다음에 쓰기가 성공
        try harness.unblockQueueWrites()

        await harness.model.saveAndFinish()

        #expect(await harness.queued().count == 1)
        #expect(harness.recorder.closeCount == 1)
    }

    @Test(
        "CAP-01 V8 흐림 점수 0.29(기준 0.3) → 흐림 카드, 완료·다음 쪽을 불러도 큐 0장, 흐림 카드 그대로. 그대로 쓰기 → 큐 1장, 닫기 1번"
    )
    func confirmButtonsIgnoreBlurCard() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, scores: [0.29], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await harness.openAndShoot()
        #expect(harness.model.card == .blur)

        await harness.model.saveAndFinish()
        await harness.model.saveAndNext()

        #expect(await harness.queued().isEmpty)
        #expect(harness.model.card == .blur)

        await harness.model.useAnyway()

        #expect(await harness.queued().count == 1)
        #expect(harness.recorder.closeCount == 1)
    }

    // MARK: 위 닫기 (CAP-10, CAP-01)

    @Test(
        "CAP-10 V11 화면을 열면 savedHere 0. 다음 쪽 한 번 → 1. 다시 찍기만 한 번 → 0 그대로. 같은 세션으로 모델을 새로 만들면 0"
    )
    func savedHereCountsThisScreen() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let saved = ConfirmCardHarness(directory: directory, scores: [0.8])
        await saved.model.onAppear()

        #expect(saved.model.savedHere == 0)

        await saved.model.shutter(CaptureFixtures.raw)
        await saved.model.saveAndNext()

        #expect(saved.model.savedHere == 1)

        // 다시 찍기만
        let retakeDirectory = UploadQueueDirectory()
        defer { retakeDirectory.tearDown() }
        let retaken = ConfirmCardHarness(directory: retakeDirectory, scores: [0.8])
        await retaken.openAndShoot()
        retaken.model.retake()

        #expect(retaken.model.savedHere == 0)

        // 같은 세션, 새 모델
        let reopened = ConfirmCardHarness(directory: directory, scores: [0.8])
        await reopened.model.onAppear()

        #expect(reopened.model.savedHere == 0)
    }

    @Test(
        "CAP-01 V12 확인 카드에서 위 닫기 → 큐 1장, 닫기 1번. 대조군: 흐림 카드 → 큐 0장, 닫기 1번 / 카드 없음 → 큐 0장, 닫기 1번 / 저장 실패 → 닫기 0번, 카드 남음"
    )
    func closeSavesConfirmCard() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()

        await harness.model.close()

        #expect(await harness.queued().count == 1)
        #expect(harness.recorder.closeCount == 1)

        // 대조군: 흐림 카드
        let blurDirectory = UploadQueueDirectory()
        defer { blurDirectory.tearDown() }
        let blurry = ConfirmCardHarness(
            directory: blurDirectory, scores: [0.29], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await blurry.openAndShoot()
        #expect(blurry.model.card == .blur)

        await blurry.model.close()

        #expect(await blurry.queued().isEmpty)
        #expect(blurry.recorder.closeCount == 1)

        // 대조군: 카드 없음
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = ConfirmCardHarness(directory: emptyDirectory, scores: [0.8])
        await empty.model.onAppear()

        await empty.model.close()

        #expect(await empty.queued().isEmpty)
        #expect(empty.recorder.closeCount == 1)

        // 대조군: 저장 실패
        let failDirectory = UploadQueueDirectory()
        defer { failDirectory.tearDown() }
        let failing = ConfirmCardHarness(directory: failDirectory, scores: [0.8])
        await failing.openAndShoot()
        try failing.blockQueueWrites()

        await failing.model.close()

        #expect(failing.recorder.closeCount == 0)
        #expect(failing.model.card == .thumbnail)
    }

    // MARK: 다시 찍기 모드 (REV-08)

    @Test(
        "REV-08 V14 다시 찍기 모드(p-1, 3)에서 셔터 → 확인 카드, \"이 쪽을 이 사진으로 바꿔요\", 다음 쪽 없음. 완료 → 큐 1장(p-1, 3), 닫기 1번. 대조군: 보통 모드 사진 수 3 → \"4번째 사진이에요\", 다음 쪽 있음"
    )
    func retakeModeConfirmCard() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, mode: .retake(replacesPhotoId: "p-1", shotOrder: 3), scores: [0.8])
        await harness.openAndShoot()

        #expect(harness.model.card == .thumbnail)
        #expect(harness.model.pendingDetail == "이 쪽을 이 사진으로 바꿔요")
        #expect(harness.model.showsNextPage == false)

        await harness.model.saveAndFinish()

        let queued = await harness.queued()
        #expect(queued.count == 1)
        #expect(queued.first?.replacesPhotoId == "p-1")
        #expect(queued.first?.shotOrder == 3)
        #expect(harness.recorder.closeCount == 1)

        // 대조군: 보통 모드
        let normalDirectory = UploadQueueDirectory()
        defer { normalDirectory.tearDown() }
        let normal = ConfirmCardHarness(directory: normalDirectory, scores: [0.8], photoCount: 3)
        await normal.openAndShoot()

        #expect(normal.model.card == .thumbnail)
        #expect(normal.model.pendingDetail == "4번째 사진이에요")
        #expect(normal.model.showsNextPage)
    }

    @Test(
        "REV-08 V16 다시 찍기 모드 확인 카드에서 saveAndNext() → 큐 1장(p-1, 3), 닫기 1번. 대조군: 보통 모드 saveAndNext() → 닫기 0번"
    )
    func retakeModeNextFinishes() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, mode: .retake(replacesPhotoId: "p-1", shotOrder: 3), scores: [0.8])
        await harness.openAndShoot()

        await harness.model.saveAndNext()

        let queued = await harness.queued()
        #expect(queued.count == 1)
        #expect(queued.first?.replacesPhotoId == "p-1")
        #expect(queued.first?.shotOrder == 3)
        #expect(harness.recorder.closeCount == 1)

        // 대조군: 보통 모드
        let normalDirectory = UploadQueueDirectory()
        defer { normalDirectory.tearDown() }
        let normal = ConfirmCardHarness(directory: normalDirectory, scores: [0.8])
        await normal.openAndShoot()

        await normal.model.saveAndNext()

        #expect(normal.recorder.closeCount == 0)
    }

    @Test("REV-08 V17 다시 찍기 모드 확인 카드에서 다시 찍기 → 큐 0장, 닫기 0번, 카드 없음, 셔터 켜짐")
    func retakeModeRetakeStays() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, mode: .retake(replacesPhotoId: "p-1", shotOrder: 3), scores: [0.8])
        await harness.openAndShoot()
        #expect(harness.model.card == .thumbnail)

        harness.model.retake()

        #expect(await harness.queued().isEmpty)
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.card == nil)
        #expect(harness.model.isShutterEnabled)
    }

    // MARK: 이어 찍기와 한도 (P-CAP-04)

    @Test(
        "P-CAP-04 V18 maxPhotosPerSession 3, 사진 수 2(확정마다 1 늘어남) → 셔터, 다음 쪽 → 큐 1장. 다시 셔터 → 한도, 카드 없음, 처리기 1번, 큐 1장. 대조군: 한도 4 → 확인 카드, \"4번째 사진이에요\""
    )
    func nextPageStillHitsLimit() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, scores: [0.8], config: CaptureFixtures.config(maxPhotosPerSession: 3),
            photoCount: 2, photoCountGrowsOnConfirm: true)
        await harness.openAndShoot()
        #expect(harness.model.card == .thumbnail)

        await harness.model.saveAndNext()

        #expect(await harness.queued().count == 1)

        await harness.model.shutter(CaptureFixtures.raw)

        #expect(harness.model.showsPhotoLimit)
        #expect(harness.model.card == nil)
        #expect(harness.processor.callCount == 1)
        #expect(await harness.queued().count == 1)

        // 대조군: 한도 4
        let roomDirectory = UploadQueueDirectory()
        defer { roomDirectory.tearDown() }
        let room = ConfirmCardHarness(
            directory: roomDirectory, scores: [0.8], config: CaptureFixtures.config(maxPhotosPerSession: 4),
            photoCount: 2, photoCountGrowsOnConfirm: true)
        await room.openAndShoot()
        await room.model.saveAndNext()

        await room.model.shutter(CaptureFixtures.raw)

        #expect(room.model.showsPhotoLimit == false)
        #expect(room.model.card == .thumbnail)
        #expect(room.model.pendingDetail == "4번째 사진이에요")
    }

    // MARK: 막힌 셔터와 중복 (CAP-01)

    @Test("CAP-01 V19 흐림 카드(점수 0.29)에서 셔터 한 번 더 → 처리기 1번, cardBlurScore 0.29 그대로, 큐 0장")
    func blurCardBlocksShutter() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(
            directory: directory, scores: [0.29, 0.9], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await harness.openAndShoot()
        #expect(harness.model.card == .blur)

        await harness.model.shutter(CaptureFixtures.raw)

        #expect(harness.processor.callCount == 1)
        #expect(harness.model.cardBlurScore == 0.29)
        #expect(await harness.queued().isEmpty)
    }

    @Test(
        "CAP-01 V20 확인 카드에서 close() 둘을 함께 → 큐 1장, 닫기 1번. 완료와 close()를 함께 → 큐 1장. 대조군: 셔터, 다음 쪽, 셔터, close() → 큐 2장"
    )
    func doubleCloseSavesOnce() async throws {
        // close() 둘
        let closeDirectory = UploadQueueDirectory()
        defer { closeDirectory.tearDown() }
        let closeGate = UploadGate()
        let closing = ConfirmCardHarness(directory: closeDirectory, scores: [0.8], confirmGate: closeGate)
        await closing.openAndShoot()

        do {
            async let first: Void = closing.model.close()
            async let second: Void = closing.model.close()
            await holdThenOpen(closeGate, recorder: closing.recorder)
            await first
            await second
        }

        #expect(await closing.queued().count == 1)
        #expect(closing.recorder.closeCount == 1)

        // 완료와 close()
        let mixedDirectory = UploadQueueDirectory()
        defer { mixedDirectory.tearDown() }
        let mixedGate = UploadGate()
        let mixed = ConfirmCardHarness(directory: mixedDirectory, scores: [0.8], confirmGate: mixedGate)
        await mixed.openAndShoot()

        do {
            async let first: Void = mixed.model.saveAndFinish()
            async let second: Void = mixed.model.close()
            await holdThenOpen(mixedGate, recorder: mixed.recorder)
            await first
            await second
        }

        #expect(await mixed.queued().count == 1)

        // 대조군: 셔터, 다음 쪽, 셔터, close()
        let controlDirectory = UploadQueueDirectory()
        defer { controlDirectory.tearDown() }
        let control = ConfirmCardHarness(directory: controlDirectory, scores: [0.8])
        await control.openAndShoot()
        await control.model.saveAndNext()
        await control.model.shutter(CaptureFixtures.raw)

        await control.model.close()

        #expect(await control.queued().count == 2)
    }
}

/// 앞 호출이 저장 중(`onConfirmed`가 문에 걸림)이 되기를 기다리고, 뒤 호출이 들어갈 틈을 준 뒤 문을 연다.
/// 앞 호출이 문에 오지 않아도(구현이 다르면) 끝에는 문을 연다.
@MainActor
private func holdThenOpen(_ gate: UploadGate, recorder: CaptureRecorder) async {
    _ = await waitOnMain { recorder.confirmedCount >= 1 }
    try? await Task.sleep(for: .milliseconds(100))
    gate.open()
}
