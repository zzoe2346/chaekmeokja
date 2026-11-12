import CoreGraphics
import Foundation
import Testing

@testable import Chaekmeokja

/// 진짜 Vision처럼 취소를 보는 가짜 인식기. 잠깐 기다린 뒤 줄 하나를 준다. 취소되면 `CancellationError`를 던진다.
private struct CancellationAwareRecognizer: TextRecognizing {
    func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
        try await Task.sleep(for: .milliseconds(50))
        return [UploadOcrFixtures.line(text: "취소 뒤 문장", y: 0.5)]
    }
}

/// 썸네일 카드 자동 확정은 SwiftUI `.task(id: card)` 안에서 `enqueue`를 부르고, 확정이 `card`를 바꿔 그 작업을 취소한다.
/// 그 취소가 기기 OCR까지 가면 `clientOcr` 없이 등록된다(CAP-07, 2026-11-12 iPhone 확인).
@Suite
struct UploadClientOcrCancelTests {
    @Test(
        "CAP-07 부르는 쪽 작업이 취소된 채 enqueue하면 → ocr.json이 생기고 등록에 clientOcr가 담김 / clientOcr 없이 등록되지 않음"
    )
    func keepsOcrWhenCallerIsCancelled() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let api = FakePhotoUploadAPI()
        let queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: api,
            uploader: FakeBackgroundUploader(),
            ocr: ClientOcrMaker(recognizer: CancellationAwareRecognizer()),
            now: { UploadQueueFixtures.now }
        )
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        let caller = Task {
            try await queue.enqueue(
                sessionId: UploadQueueFixtures.sessionId,
                jpeg: jpeg,
                shotOrder: 1,
                blurScore: 0.8,
                clientOcrLimits: UploadOcrFixtures.serverLimits
            )
        }
        caller.cancel()
        let meta = try await caller.value

        let ocrFile = await queue.photoDirectory(key: meta.key).appendingPathComponent(UploadOcrFixtures.ocrFileName)
        #expect(FileManager.default.fileExists(atPath: ocrFile.path))
        await queue.trigger()
        #expect(api.registerCalls.count == 1)
        let sent = try #require(api.registerCalls.first?.request.clientOcr)
        let object = try UploadOcrFixtures.object(sent)
        #expect(UploadOcrFixtures.line("취소 뒤 문장", in: object) != nil)
    }
}
