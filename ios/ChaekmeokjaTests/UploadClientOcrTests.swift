import APIClient
import CoreGraphics
import Foundation
import Testing

@testable import Chaekmeokja

/// 찍은 사진마다 기기 OCR 결과를 붙여 등록한다(CAP-07). 인식기는 가짜.
@Suite
struct UploadClientOcrTests {
    @Test(
        "CAP-07 V17 가짜 인식기가 Vision 좌표로 줄 둘(위 줄 y 0.8, 아래 줄 y 0.1)을 주면 → 보낸 clientOcr.version 1, 위 줄 box.y < 아래 줄 box.y / 뒤집지 않은 값(0.8)이 아님"
    )
    func sendsTopLeftOriginBoxes() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        // Vision 좌표(원점 왼쪽 아래). 위 줄 y 0.8·h 0.05 → 왼쪽 위 원점 y 0.15, 아래 줄 y 0.1·h 0.05 → 0.85.
        let recognizer = UploadOcrRecognizer.fixed([
            UploadOcrFixtures.line(text: "아래 줄", y: 0.1, height: 0.05),
            UploadOcrFixtures.line(text: "위 줄", y: 0.8, height: 0.05),
        ])
        let harness = UploadOcrHarness(directory: directory, recognizer: recognizer)
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        _ = try await harness.enqueue(jpeg: jpeg)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        let sent = try #require(harness.api.registerCalls.first?.request.clientOcr)
        let object = try UploadOcrFixtures.object(sent)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
        let topY = try #require(UploadOcrFixtures.boxY(UploadOcrFixtures.line("위 줄", in: object)))
        let bottomY = try #require(UploadOcrFixtures.boxY(UploadOcrFixtures.line("아래 줄", in: object)))
        #expect(topY < bottomY)
        #expect(abs(topY - 0.15) < 0.000_001)
        #expect(abs(bottomY - 0.85) < 0.000_001)
        // 대조: 뒤집지 않은 Vision 값이 아니다
        #expect(topY != 0.8)
        #expect(bottomY != 0.1)
    }

    @Test(
        "CAP-07 V17 원본 4032×3024를 찍으면 → 인식기가 받은 이미지와 보낸 imageWidth·imageHeight가 올리는 JPEG 크기(2048×1536) / 원본 크기(4032×3024)가 아님"
    )
    @MainActor
    func recognizesUploadedJPEG() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let recognizer = UploadOcrRecognizer.fixed([UploadOcrFixtures.line(text: "우리는 매일 글을 읽는다", y: 0.5)])
        let upload = UploadOcrHarness(directory: directory, recognizer: recognizer)
        let recorder = CaptureRecorder()
        let config = UploadOcrFixtures.config()
        let model = CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            camera: FakeCameraAccess(.authorized),
            processor: PhotoProcessor(detector: NoDocumentDetector()),
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: upload.queue,
            config: { config },
            photoCount: { 0 },
            now: { CaptureFixtures.shotAt },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: { recorder.confirmed() },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() }
        )
        let raw = try #require(UploadOcrFixtures.jpeg(width: 4032, height: 3024))
        await model.onAppear()

        await model.shutter(raw)
        #expect(model.card == .thumbnail)
        // 썸네일 카드에서 닫기 → 그 사진을 확정한다
        await model.close()

        let queued = await upload.queue.items()
        #expect(queued.count == 1)
        await upload.queue.trigger()

        // 인식기가 받은 이미지 = 올리는 JPEG(긴 변 2048)
        #expect(recognizer.receivedSizes == [UploadOcrImageSize(width: 2048, height: 1536)])
        #expect(recognizer.receivedSizes != [UploadOcrImageSize(width: 4032, height: 3024)])
        let start = try #require(upload.uploader.starts.first)
        let uploadedJPEG = try Data(contentsOf: start.file)
        let uploaded = try #require(PhotoProcessingFixtures.decoded(uploadedJPEG))
        #expect(uploaded.width == 2048)
        #expect(uploaded.height == 1536)

        let sent = try #require(upload.api.registerCalls.first?.request.clientOcr)
        let object = try UploadOcrFixtures.object(sent)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
        #expect(UploadOcrFixtures.number(object["imageWidth"]) == 2048)
        #expect(UploadOcrFixtures.number(object["imageHeight"]) == 1536)
        #expect(UploadOcrFixtures.number(object["imageWidth"]) != 4032)
        #expect(UploadOcrFixtures.number(object["imageHeight"]) != 3024)
    }

    @Test(
        "CAP-07 V19 등록이 네트워크 오류로 실패한 뒤 다시 등록 → 두 요청의 clientOcr가 바이트까지 같고 인식기는 한 번만 불림"
    )
    func resendsSameClientOcrAfterNetworkFailure() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        // 부를 때마다 글이 다른 인식기. 다시 OCR하면 보낸 바이트가 달라진다.
        let harness = UploadOcrHarness(directory: directory, recognizer: .numbered())
        harness.api.scriptRegister(.failure(UploadQueueFixtures.offline))
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        let meta = try await harness.enqueue(jpeg: jpeg)
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 1)
        #expect(await harness.item(meta.key)?.state == .captured)

        // 연결 복구 알림
        await harness.queue.trigger()

        #expect(harness.api.registerCalls.count == 2)
        #expect(harness.api.registerCalls.map(\.idempotencyKey) == [meta.key, meta.key])
        let first = try #require(harness.api.registerCalls.first?.request.clientOcr)
        let second = try #require(harness.api.registerCalls.last?.request.clientOcr)
        #expect(first == second)
        let object = try UploadOcrFixtures.object(first)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
        #expect(harness.recognizer.callCount == 1)
        #expect(await harness.item(meta.key)?.state == .put)
    }

    @Test(
        "CAP-07 V19 다시 찍기(replacesPhotoId)로 바꾼 사진 → 인식기가 새 JPEG로 한 번 더 불리고 보낸 clientOcr가 옛 사진의 것과 다름"
    )
    func retakeRunsOcrOnNewJPEG() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(directory: directory, recognizer: .numbered())
        let oldJPEG = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))
        let newJPEG = try #require(UploadOcrFixtures.jpeg(width: 600, height: 800))

        let old = try await harness.enqueue(jpeg: oldJPEG, shotOrder: 1)
        await harness.queue.trigger()
        await harness.finishUpload(key: old.key, succeeded: true)
        let oldPhotoId = try #require(await harness.item(old.key)?.photoId)
        #expect(await harness.item(old.key)?.state == .uploaded)
        let oldSent = try #require(harness.api.registerCalls.first?.request.clientOcr)

        // 다시 찍기(REV-08)
        let retake = try await harness.enqueue(jpeg: newJPEG, shotOrder: 1, replacesPhotoId: oldPhotoId)
        await harness.queue.trigger()

        #expect(harness.recognizer.callCount == 2)
        #expect(
            harness.recognizer.receivedSizes == [
                UploadOcrImageSize(width: 300, height: 400), UploadOcrImageSize(width: 600, height: 800),
            ])
        #expect(harness.api.registerCalls.count == 2)
        let call = try #require(harness.api.registerCalls.last)
        #expect(call.idempotencyKey == retake.key)
        #expect(call.request.replacesPhotoId == oldPhotoId)
        let newSent = try #require(call.request.clientOcr)
        #expect(newSent != oldSent)
        let object = try UploadOcrFixtures.object(newSent)
        #expect(UploadOcrFixtures.number(object["imageWidth"]) == 600)
        #expect(UploadOcrFixtures.number(object["imageHeight"]) == 800)
    }

    @Test(
        "CAP-07 V20 앱을 다시 켜 등록 전 사진을 이어서 등록 → 저장해 둔 ocr.json의 내용을 보냄, 인식기는 불리지 않음"
    )
    func reopenedQueueSendsSavedClientOcr() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let before = UploadOcrHarness(directory: directory, recognizer: .numbered())
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        let meta = try await before.enqueue(jpeg: jpeg)
        #expect(before.recognizer.callCount == 1)
        #expect(before.api.registerCalls.isEmpty)
        let savedFile = await before.ocrFile(key: meta.key)
        let saved = try Data(contentsOf: savedFile)
        let savedObject = try UploadOcrFixtures.object(saved)
        #expect(UploadOcrFixtures.number(savedObject["version"]) == 1)

        // 앱을 다시 켬: 같은 폴더·사용자로 새 큐, 새 인식기
        let after = before.reopened(recognizer: .numbered())
        #expect(await after.item(meta.key)?.state == .captured)
        await after.queue.trigger()

        #expect(after.api.registerCalls.count == 1)
        let call = try #require(after.api.registerCalls.first)
        #expect(call.idempotencyKey == meta.key)
        #expect(call.request.clientOcr == saved)
        #expect(after.recognizer.callCount == 0)
        #expect(await after.item(meta.key)?.state == .put)
    }

    @Test(
        "CAP-07 V20 사진을 지우면(오래된 캐시 정리, removeAll) → ocr.json도 없음 / 지우기 전에는 사진 폴더에 ocr.json이 있음"
    )
    func deletingPhotoDeletesClientOcr() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(directory: directory, recognizer: .numbered())
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        // 올라간 사진 → 캐시 정리로 지움
        let uploaded = try await harness.enqueue(jpeg: jpeg, shotOrder: 1)
        await harness.queue.trigger()
        await harness.finishUpload(key: uploaded.key, succeeded: true)
        #expect(await harness.item(uploaded.key)?.state == .uploaded)
        let uploadedOcr = await harness.ocrFile(key: uploaded.key)
        #expect(FileManager.default.fileExists(atPath: uploadedOcr.path))

        await harness.queue.pruneCache(maxAgeDays: 30, maxMegabytes: 0)

        #expect(await harness.item(uploaded.key) == nil)
        #expect(FileManager.default.fileExists(atPath: uploadedOcr.path) == false)
        #expect(UploadOcrFixtures.ocrFiles(under: directory.userDirectory()).isEmpty)

        // 안 올라간 사진 → 사용자 폴더 전체 지움
        let captured = try await harness.enqueue(jpeg: jpeg, shotOrder: 2)
        let capturedOcr = await harness.ocrFile(key: captured.key)
        #expect(FileManager.default.fileExists(atPath: capturedOcr.path))

        await harness.queue.removeAll()

        #expect(FileManager.default.fileExists(atPath: capturedOcr.path) == false)
        #expect(UploadOcrFixtures.ocrFiles(under: directory.url).isEmpty)
    }

    @Test(
        "CAP-07 V21 인식기가 오류를 내거나 줄 0개 → 사진은 등록·올리기까지 가고 clientOcr null / 정상 결과 → 객체"
    )
    func recognizerFailureRegistersWithoutClientOcr() async throws {
        let cases: [(name: String, recognizer: UploadOcrRecognizer)] = [
            ("인식기 오류", UploadOcrRecognizer { _ in throw UploadOcrRecognizerError() }),
            ("줄 0개", .fixed([])),
        ]
        for (name, recognizer) in cases {
            let sent = try await registeredClientOcr(recognizer: recognizer, name: name)
            #expect(sent.registered, "\(name)")
            #expect(sent.clientOcr == nil, "\(name)")
            #expect(sent.recognizerCalls == 1, "\(name)")
        }

        // 대조: 정상 결과
        let normal = try await registeredClientOcr(
            recognizer: .fixed([UploadOcrFixtures.line(text: "좋은 문장", y: 0.5)]), name: "정상")
        #expect(normal.registered)
        let object = try UploadOcrFixtures.object(normal.clientOcr)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
    }

    @Test(
        "CAP-07 V21 상한(262144, 300, 120, 500)을 넘는 결과(줄 301개, 줄 글 501자, 한 줄 단어 121개) → 사진은 등록·올리기까지 가고 clientOcr null / 줄 300개, 줄 글 500자, 단어 120개 → 객체"
    )
    func overLimitRegistersWithoutClientOcr() async throws {
        let over: [(name: String, lines: [RecognizedLine])] = [
            ("줄 301개", UploadOcrFixtures.lines(count: 301)),
            ("줄 글 501자", [UploadOcrFixtures.line(text: String(repeating: "가", count: 501), y: 0.5)]),
            ("단어 121개", [UploadOcrFixtures.line(text: Self.words(121), y: 0.5)]),
        ]
        for (name, lines) in over {
            let sent = try await registeredClientOcr(recognizer: .fixed(lines), name: name)
            #expect(sent.registered, "\(name)")
            #expect(sent.clientOcr == nil, "\(name)")
        }

        // 대조: 상한 안
        let lines300 = try await registeredClientOcr(
            recognizer: .fixed(UploadOcrFixtures.lines(count: 300)), name: "줄 300개")
        #expect(lines300.registered)
        let lines300Object = try UploadOcrFixtures.object(lines300.clientOcr)
        #expect((lines300Object["lines"] as? [[String: Any]])?.count == 300)

        let chars500Text = String(repeating: "가", count: 500)
        let chars500 = try await registeredClientOcr(
            recognizer: .fixed([UploadOcrFixtures.line(text: chars500Text, y: 0.5)]), name: "줄 글 500자")
        #expect(chars500.registered)
        let chars500Object = try UploadOcrFixtures.object(chars500.clientOcr)
        #expect(UploadOcrFixtures.line(chars500Text, in: chars500Object) != nil)

        let words120Text = Self.words(120)
        let words120 = try await registeredClientOcr(
            recognizer: .fixed([UploadOcrFixtures.line(text: words120Text, y: 0.5)]), name: "단어 120개")
        #expect(words120.registered)
        let words120Object = try UploadOcrFixtures.object(words120.clientOcr)
        let words120Line = UploadOcrFixtures.line(words120Text, in: words120Object)
        #expect((words120Line?["words"] as? [[String: Any]])?.count == 120)
    }

    // MARK: 도우미

    /// 새 폴더의 큐에 사진 1장을 넣고 한 번 돈다. 등록 1번·PUT 1건까지 갔는지와 보낸 `clientOcr`.
    private func registeredClientOcr(
        recognizer: UploadOcrRecognizer, name: String
    ) async throws -> (registered: Bool, clientOcr: Data?, recognizerCalls: Int) {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(directory: directory, recognizer: recognizer)
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        let meta = try await harness.enqueue(jpeg: jpeg)
        await harness.queue.trigger()

        let calls = harness.api.registerCalls
        let state = await harness.item(meta.key)?.state
        let registered =
            calls.count == 1 && calls.first?.idempotencyKey == meta.key
            && harness.uploader.starts.map(\.key) == [meta.key] && state == .put
        #expect(registered, "\(name): 등록 \(calls.count)번, PUT \(harness.uploader.starts.count)건")
        return (registered, calls.first?.request.clientOcr, recognizer.callCount)
    }

    /// 공백으로 이은 단어 `count`개("w1 w2 …").
    private static func words(_ count: Int) -> String {
        (1...count).map { "w\($0)" }.joined(separator: " ")
    }
}
