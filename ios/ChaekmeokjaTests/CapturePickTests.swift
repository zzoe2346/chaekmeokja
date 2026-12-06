import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 찍은 직후 확인 카드에서 문장 고르기: 확정과 시트, 찾는 중에서 고르기로, 못 읽음과 다시 찍기, 고르고 다음 쪽.
@MainActor
@Suite
struct CapturePickTests {
    @Test(
        "PICK-01 V1 확인 카드의 이 쪽 문장 고르기 → 큐 1장, 확정 1번, 올리기 1번, 카드 닫힘, 시트는 찾는 중, 카메라 닫기 0번. 대조군: 누르기 전 큐 0장, 상태 줄 보임 / 흐림 카드, 다시 찍기 모드, 고르기 없는 촬영은 상태 줄 없음"
    )
    func pickConfirmsAndOpensFinding() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = PickHarness(directory: directory)
        await harness.openAndShoot()

        // 대조군: 누르기 전
        #expect(harness.model.card == .thumbnail)
        #expect(harness.model.showsPickRow)
        #expect(await harness.upload.queue.items().isEmpty)
        #expect(harness.model.pick == nil)

        await harness.model.pickSentences()

        let queued = await harness.upload.queue.items()
        #expect(queued.count == 1)
        #expect(queued.first?.state == .captured)
        #expect(queued.first?.shotOrder == 1)
        #expect(harness.recorder.confirmedCount == 1)
        #expect(harness.recorder.triggerCount == 1)
        #expect(harness.model.card == nil)
        #expect(harness.model.showsPickRow == false)
        let pick = try #require(harness.model.pick)
        #expect(pick.phase == .finding)
        #expect(pick.ordinalText == "1번째 사진")
        #expect(harness.recorder.closeCount == 0)

        // 대조군: 흐림 카드
        let blurDirectory = UploadQueueDirectory()
        defer { blurDirectory.tearDown() }
        let blur = PickHarness(directory: blurDirectory, scores: [0.1])
        await blur.openAndShoot()
        #expect(blur.model.card == .blur)
        #expect(blur.model.showsPickRow == false)

        // 대조군: 다시 찍기 모드(되짚어 보기에서 연 것)
        let retakeDirectory = UploadQueueDirectory()
        defer { retakeDirectory.tearDown() }
        let retake = PickHarness(directory: retakeDirectory, mode: .retake(replacesPhotoId: "ph_9", shotOrder: 2))
        await retake.openAndShoot()
        #expect(retake.model.card == .thumbnail)
        #expect(retake.model.showsPickRow == false)

        // 대조군: 고르기 없는 촬영
        let plainDirectory = UploadQueueDirectory()
        defer { plainDirectory.tearDown() }
        let plain = PickHarness(directory: plainDirectory, withPick: false)
        await plain.openAndShoot()
        #expect(plain.model.card == .thumbnail)
        #expect(plain.model.showsPickRow == false)
        await plain.model.pickSentences()
        #expect(plain.model.pick == nil)
        #expect(await plain.upload.queue.items().isEmpty)
    }

    @Test(
        "PICK-01 V2 찾는 중, 사진이 다 올라가기 전 → 조회 0번. 올라간 뒤 → 조회 1번(processing, pollAfterMs 2000)이고 찾는 중. 1.999초 → 조회 1번, 2초 → 2번째 조회, ready → 고르기, 표시한 문장 1-2가 골라져 있고 추천 3-3은 안 골라짐"
    )
    func resultTurnsFindingIntoPicking() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let reviewAPI = FakeReviewAPI(
            PickFixtures.fresh([PickFixtures.analyzing("ph_1", shotOrder: 1)], pollAfterMs: 2000),
            PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil))
        let harness = PickHarness(directory: directory, reviewAPI: reviewAPI)
        await harness.openAndShoot()
        await harness.model.pickSentences()
        let pick = try #require(harness.model.pick)

        // 올라가기 전: 서버를 부르지 않는다
        await pick.poll()
        await pick.poll()
        #expect(reviewAPI.callCount == 0)
        #expect(pick.phase == .finding)

        _ = try await harness.finishUpload(photoId: "ph_1")
        await pick.poll()

        #expect(reviewAPI.calls == [ReviewLoadCall(sessionId: "se_1", ifNoneMatch: nil)])
        #expect(pick.photoId == "ph_1")
        #expect(pick.phase == .finding)

        harness.clock.set(CaptureFixtures.afterShot(1.999))
        await pick.poll()
        #expect(reviewAPI.callCount == 1)

        harness.clock.set(CaptureFixtures.afterShot(2))
        await pick.poll()

        #expect(reviewAPI.callCount == 2)
        #expect(pick.phase == .picking)
        #expect(pick.rows.map(\.range) == [PickFixtures.range(1, 2), PickFixtures.range(3, 3)])
        #expect(pick.rows.map(\.isSelected) == [true, false])
        #expect(pick.selectedRanges == [PickFixtures.range(1, 2)])
    }

    @Test(
        "PICK-01 V3 결과가 low_ocr → 못 읽음. 다시 찍기 → 시트 닫힘, 다시 찍기 모드(ph_1, 1번째), 찍고 다음 쪽 → 큐에 ph_1을 바꾸는 사진(shotOrder 1), 보통 모드로 돌아와 카메라 닫기 0번. 대조군: failed도 못 읽음 / ready는 고르기"
    )
    func unreadableRetakesInPlace() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let reviewAPI = FakeReviewAPI(
            PickFixtures.fresh([PickFixtures.unreadable("ph_1", shotOrder: 1)], pollAfterMs: nil))
        let harness = PickHarness(directory: directory, reviewAPI: reviewAPI)
        try await harness.openPickAndUpload()

        let pick = try #require(harness.model.pick)
        #expect(pick.phase == .unreadable)

        harness.model.retakeFromPick()

        #expect(harness.model.pick == nil)
        #expect(harness.model.mode == .retake(replacesPhotoId: "ph_1", shotOrder: 1))
        #expect(harness.model.isShutterEnabled)
        #expect(harness.model.showsNextPage)

        await harness.model.shutter(CaptureFixtures.raw)
        await harness.model.saveAndNext()

        let queued = await harness.upload.queue.items()
        #expect(queued.count == 2)
        let replacing = queued.filter { $0.replacesPhotoId == "ph_1" }
        #expect(replacing.map(\.shotOrder) == [1])
        #expect(harness.model.mode == .normal)
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.isShutterEnabled)

        // 대조군: failed
        let failedDirectory = UploadQueueDirectory()
        defer { failedDirectory.tearDown() }
        let failed = PickHarness(
            directory: failedDirectory,
            reviewAPI: FakeReviewAPI(
                PickFixtures.fresh(
                    [PickFixtures.unreadable("ph_1", shotOrder: 1, status: .failed)], pollAfterMs: nil)))
        try await failed.openPickAndUpload()
        #expect(failed.model.pick?.phase == .unreadable)

        // 대조군: ready
        let readyDirectory = UploadQueueDirectory()
        defer { readyDirectory.tearDown() }
        let ready = PickHarness(
            directory: readyDirectory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil)))
        try await ready.openPickAndUpload()
        #expect(ready.model.pick?.phase == .picking)
    }

    @Test(
        "PICK-01 V4 고르기에서 표시 1-2를 풀고 추천 3-3을 고른 뒤 고르고 다음 쪽 → 시트 닫힘, 카메라 닫기 0번, 셔터 켜짐, 남긴 고르기 se_1의 ph_1 = [3-3]. 큐를 다시 열어도 같음. 대조군: 나중에 고르기 → 남긴 것 없음 / 완료 → 남기고 카메라 닫기 1번"
    )
    func keepPicksAndNextStaysOnCamera() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let reviewAPI = FakeReviewAPI(PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil))
        let harness = PickHarness(directory: directory, reviewAPI: reviewAPI)
        try await harness.openPickAndUpload()
        let pick = try #require(harness.model.pick)
        #expect(pick.phase == .picking)

        pick.toggle(PickFixtures.range(1, 2))
        pick.toggle(PickFixtures.range(3, 3))
        #expect(pick.selectedRanges == [PickFixtures.range(3, 3)])

        await harness.model.keepPicksAndNext()

        #expect(harness.model.pick == nil)
        #expect(harness.recorder.closeCount == 0)
        #expect(harness.model.isShutterEnabled)
        #expect(await harness.upload.queue.capturePicks(sessionId: "se_1") == ["ph_1": [PickFixtures.range(3, 3)]])
        // 앱을 껐다 켬
        let reopened = harness.upload.reopened()
        #expect(await reopened.queue.capturePicks(sessionId: "se_1") == ["ph_1": [PickFixtures.range(3, 3)]])

        // 대조군: 나중에 고르기
        let laterDirectory = UploadQueueDirectory()
        defer { laterDirectory.tearDown() }
        let later = PickHarness(
            directory: laterDirectory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil)))
        try await later.openPickAndUpload()
        #expect(later.model.pick?.phase == .picking)
        later.model.pickLater()
        #expect(later.model.pick == nil)
        #expect(later.recorder.closeCount == 0)
        #expect(await later.upload.queue.capturePicks(sessionId: "se_1").isEmpty)

        // 대조군: 완료
        let doneDirectory = UploadQueueDirectory()
        defer { doneDirectory.tearDown() }
        let done = PickHarness(
            directory: doneDirectory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil)))
        try await done.openPickAndUpload()
        await done.model.keepPicksAndFinish()
        #expect(done.model.pick == nil)
        #expect(done.recorder.closeCount == 1)
        #expect(await done.upload.queue.capturePicks(sessionId: "se_1") == ["ph_1": [PickFixtures.range(1, 2)]])
    }

    @Test(
        "PICK-03 V3 고르기 시트에서 표시 없는 사진 → 처음부터 전체 문장 펼침, 6을 누르고 고르고 다음 쪽 → 남긴 고르기 ph_1 = [6-6]. 대조군: 표시 있는 사진 → 펼치지 않음"
    )
    func pickSheetOpensPageSentencesWithoutMarks() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = PickHarness(
            directory: directory,
            reviewAPI: FakeReviewAPI(
                PickFixtures.fresh([ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready)], pollAfterMs: nil)),
            sentencesAPI: FakeReviewSentencesAPI(.success(ReviewSelectFixtures.sentences(marked: [], recommended: []))))
        try await harness.openPickAndUpload()
        let pick = try #require(harness.model.pick)
        #expect(pick.phase == .picking)
        #expect(pick.opensPageSentences)

        await pick.loadPageSentences()
        #expect(pick.pageRows.map(\.range.start) == [1, 2, 3, 4, 5, 6, 7, 8, 9])
        pick.tapSentence(idx: 6)
        await harness.model.keepPicksAndNext()

        #expect(await harness.upload.queue.capturePicks(sessionId: "se_1") == ["ph_1": [PickFixtures.range(6, 6)]])

        // 대조군: 표시 있는 사진
        let markedDirectory = UploadQueueDirectory()
        defer { markedDirectory.tearDown() }
        let marked = PickHarness(
            directory: markedDirectory,
            reviewAPI: FakeReviewAPI(PickFixtures.fresh([PickFixtures.ready("ph_1", shotOrder: 1)], pollAfterMs: nil)))
        try await marked.openPickAndUpload()
        #expect(marked.model.pick?.opensPageSentences == false)
    }
}
