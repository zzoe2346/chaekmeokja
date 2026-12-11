import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 스캔(탭 바 오른쪽 버튼)의 사진 한도 알림. 독서 문구 대신 "한 번에", 버튼은 "그만 찍기"(완료와 같은 길).
@MainActor
@Suite
struct ScanPhotoLimitTests {
    @Test(
        "스캔 maxPhotosPerSession 2, 2장 찍음 → 셔터가 한도 알림 \"한 번에 사진 2장까지 찍을 수 있어요\". 그만 찍기 → 서랍 세션에 2장, 끝내고 문장 고르기로. 대조군: 1장이면 찍힘"
    )
    func scanLimitStopsCapturing() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let drawerAPI = FakeDrawerAPI()
        let sessionAPI = FakeSessionReadingAPI(
            end: [.success(ScanDrawerFixtures.session(id: "ses_any", bookId: nil))])
        let queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: FakePhotoUploadAPI(),
            uploader: RecordingBackgroundUploader(),
            now: { UploadQueueFixtures.now }
        )
        var drawerFinished: [String] = []
        let config = CaptureFixtures.config(maxPhotosPerSession: 2)
        let scan = ScanModel(
            makeCapture: { scan in
                CaptureModel(
                    sessionId: "",
                    camera: FakeCameraAccess(.authorized),
                    processor: ScriptedPhotoProcessor(scores: [0.9]),
                    photoLibrary: NoPhotoLibrary(),
                    uploadQueue: nil,
                    config: { config },
                    photoCount: { [weak scan] in scan?.photoCount ?? 0 },
                    openURL: { _ in },
                    triggerUploads: {},
                    onConfirmed: {},
                    onClose: { [weak scan] in scan?.captureClosed() },
                    onEndReading: {},
                    photoSink: { [weak scan] photo in scan?.add(photo) }
                )
            },
            sessionAPI: sessionAPI,
            uploadQueue: queue,
            config: { config },
            triggerUploads: {},
            now: { UploadQueueFixtures.now },
            onCancel: {},
            onFinished: { _ in },
            drawerAPI: drawerAPI,
            onDrawerFinished: { drawerFinished.append($0) }
        )
        let capture = try #require(scan.capture)
        await capture.onAppear()

        // 대조군: 1장이면 찍힌다
        scan.add(ScanDrawerFixtures.photo())
        await capture.shutter(CaptureFixtures.raw)
        #expect(capture.showsPhotoLimit == false)
        #expect(capture.card == .thumbnail)
        await capture.saveAndNext()
        #expect(scan.photoCount == 2)

        await capture.shutter(CaptureFixtures.raw)

        #expect(capture.isScan)
        #expect(capture.showsPhotoLimit)
        #expect(capture.photoLimitText == "한 번에 사진 2장까지 찍을 수 있어요")
        #expect(capture.card == nil)

        await capture.stopCapturingFromLimit()
        await scan.finishTask?.value

        #expect(capture.showsPhotoLimit == false)
        #expect(scan.capture == nil)
        #expect(drawerAPI.startCount == 1)
        #expect(await queue.pendingCount(sessionId: "ses_drawer") == 2)
        #expect(sessionAPI.endCalls.map(\.id) == ["ses_drawer"])
        #expect(drawerFinished == ["ses_drawer"])
    }
}
