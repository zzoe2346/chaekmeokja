import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 기기 OCR 결과 때문에 사진 올리기가 막히지 않는다(CAP-07 V21). 인식기는 가짜.
@Suite
struct UploadClientOcrRejectTests {
    private static let validationFailed = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "값을 확인해 주세요")

    @Test(
        "CAP-07 V21 clientOcr 담은 등록이 422 VALIDATION_FAILED → ocr.json 지우고 같은 키로 clientOcr 없이 다시 등록, PUT까지 감 / 폴더 남음"
    )
    func rejectedClientOcrRegistersAgainWithout() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(
            directory: directory, recognizer: .fixed([UploadOcrFixtures.line(text: "좋은 문장", y: 0.5)]))
        harness.api.scriptRegister(.failure(Self.validationFailed))
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        let meta = try await harness.enqueue(jpeg: jpeg)
        let ocrFile = await harness.ocrFile(key: meta.key)
        #expect(FileManager.default.fileExists(atPath: ocrFile.path))
        await harness.queue.trigger()

        let calls = harness.api.registerCalls
        try #require(calls.count == 2)
        #expect(calls.map(\.idempotencyKey) == [meta.key, meta.key])
        let first = try UploadOcrFixtures.object(calls.first?.request.clientOcr)
        #expect(UploadOcrFixtures.number(first["version"]) == 1)
        #expect(calls[1].request.clientOcr == nil)
        #expect(FileManager.default.fileExists(atPath: ocrFile.path) == false)
        #expect(harness.uploader.starts.map(\.key) == [meta.key])
        #expect(await harness.item(meta.key)?.state == .put)
        let folder = await harness.queue.photoDirectory(key: meta.key)
        #expect(FileManager.default.fileExists(atPath: folder.path))
        #expect(FileManager.default.fileExists(atPath: folder.appendingPathComponent("photo.jpg").path))

        // 대조: clientOcr 없이 보낸 등록이 422 → 있던 대로 사진을 지운다
        let controlDirectory = UploadQueueDirectory()
        defer { controlDirectory.tearDown() }
        let control = UploadOcrHarness(
            directory: controlDirectory, recognizer: .fixed([UploadOcrFixtures.line(text: "좋은 문장", y: 0.5)]))
        control.api.scriptRegister(.failure(Self.validationFailed))

        let controlMeta = try await control.enqueue(jpeg: jpeg, limits: nil)
        await control.queue.trigger()

        #expect(control.api.registerCalls.count == 1)
        #expect(control.api.registerCalls.first?.request.clientOcr == nil)
        #expect(control.uploader.starts.isEmpty)
        #expect(await control.item(controlMeta.key) == nil)
        let controlFolder = await control.queue.photoDirectory(key: controlMeta.key)
        #expect(FileManager.default.fileExists(atPath: controlFolder.path) == false)
    }

    @Test(
        "CAP-07 V21 상한 바이트(maxBytes)를 넘는 결과 → clientOcr null / 같은 결과에 maxBytes를 그 JSON 크기로 → 객체"
    )
    func maxBytesBoundary() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(
            directory: directory,
            recognizer: .fixed([
                UploadOcrFixtures.line(text: "우리는 매일 많은 글을 읽는다.", y: 0.5),
                UploadOcrFixtures.line(text: "좋은 문장은 오래 남는다.", y: 0.3),
            ]))
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        // 상한을 크게: JSON 크기를 잰다
        let measured = try await harness.enqueue(jpeg: jpeg, shotOrder: 1)
        await harness.queue.trigger()
        let measuredSent = try #require(sentClientOcr(harness, key: measured.key) ?? nil)
        let size = measuredSent.count
        #expect(size > 1)

        // 크기와 같음 → 객체
        let exact = try await harness.enqueue(jpeg: jpeg, shotOrder: 2, limits: Self.limits(maxBytes: size))
        await harness.queue.trigger()
        let exactSent = try #require(sentClientOcr(harness, key: exact.key) ?? nil)
        #expect(exactSent.count == size)
        let object = try UploadOcrFixtures.object(exactSent)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
        #expect(await harness.item(exact.key)?.state == .put)

        // 1 작음 → null, 사진은 PUT까지
        let under = try await harness.enqueue(jpeg: jpeg, shotOrder: 3, limits: Self.limits(maxBytes: size - 1))
        await harness.queue.trigger()
        let underSent = try #require(sentClientOcr(harness, key: under.key))
        #expect(underSent == nil)
        #expect(harness.uploader.starts.map(\.key).contains(under.key))
        #expect(await harness.item(under.key)?.state == .put)
    }

    @Test(
        "CAP-07 V21 app-config에 상한 넷 중 하나라도 없으면 → enqueue에 상한 없이(clientOcr null), 넷 다 있으면 → 객체"
    )
    func appConfigLimitsNeedAllFour() async throws {
        let full = UploadOcrFixtures.config()
        #expect(
            full.clientOcrLimits
                == ClientOcrLimits(
                    maxBytes: 262_144, maxLines: 300, maxWordsPerLine: 120, maxLineChars: 500))

        let missing: [(name: String, config: AppConfig)] = [
            ("maxBytes 없음", Self.config(maxBytes: nil, maxLines: 300, maxWordsPerLine: 120, maxLineChars: 500)),
            ("maxLines 없음", Self.config(maxBytes: 262_144, maxLines: nil, maxWordsPerLine: 120, maxLineChars: 500)),
            (
                "maxWordsPerLine 없음",
                Self.config(maxBytes: 262_144, maxLines: 300, maxWordsPerLine: nil, maxLineChars: 500)
            ),
            ("maxLineChars 없음", Self.config(maxBytes: 262_144, maxLines: 300, maxWordsPerLine: 120, maxLineChars: nil)),
            ("넷 다 없음(옛 캐시)", Self.config(maxBytes: nil, maxLines: nil, maxWordsPerLine: nil, maxLineChars: nil)),
        ]

        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = UploadOcrHarness(
            directory: directory, recognizer: .fixed([UploadOcrFixtures.line(text: "좋은 문장", y: 0.5)]))
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 300, height: 400))

        for (index, (name, config)) in missing.enumerated() {
            #expect(config.clientOcrLimits == nil, "\(name)")
            let meta = try await harness.enqueue(jpeg: jpeg, shotOrder: index + 1, limits: config.clientOcrLimits)
            await harness.queue.trigger()
            let sent = try #require(sentClientOcr(harness, key: meta.key), "\(name)")
            #expect(sent == nil, "\(name)")
            #expect(await harness.item(meta.key)?.state == .put, "\(name)")
        }

        // 대조: 넷 다 있음 → 객체
        let meta = try await harness.enqueue(jpeg: jpeg, shotOrder: missing.count + 1, limits: full.clientOcrLimits)
        await harness.queue.trigger()
        let sent = try #require(sentClientOcr(harness, key: meta.key) ?? nil)
        let object = try UploadOcrFixtures.object(sent)
        #expect(UploadOcrFixtures.number(object["version"]) == 1)
    }

    // MARK: 도우미

    /// 그 키로 보낸 첫 등록의 `clientOcr`. 등록이 없으면 nil(바깥), 등록은 있고 `clientOcr`가 없으면 `.some(nil)`.
    private func sentClientOcr(_ harness: UploadOcrHarness, key: String) -> Data?? {
        guard let call = harness.api.registerCalls.first(where: { $0.idempotencyKey == key }) else { return nil }
        return .some(call.request.clientOcr)
    }

    /// spec 상한에서 바이트 상한만 바꾼 것.
    private static func limits(maxBytes: Int) -> ClientOcrLimits {
        ClientOcrLimits(maxBytes: maxBytes, maxLines: 300, maxWordsPerLine: 120, maxLineChars: 500)
    }

    private static func config(
        maxBytes: Int?, maxLines: Int?, maxWordsPerLine: Int?, maxLineChars: Int?
    ) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            thumbnailSeconds: 2.5,
            maxPhotosPerSession: 50,
            photoClientOcrMaxBytes: maxBytes,
            photoClientOcrMaxLines: maxLines,
            photoClientOcrMaxWordsPerLine: maxWordsPerLine,
            photoClientOcrMaxLineChars: maxLineChars
        )
    }
}
