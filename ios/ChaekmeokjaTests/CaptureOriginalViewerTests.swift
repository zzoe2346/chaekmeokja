import APIClient
import Foundation
import OSLog
import Testing

@testable import Chaekmeokja

/// S06 원본 보기(CAP-09): 열고 닫기, 원본 보기의 세 버튼, 저장 실패, 개인정보.
@MainActor
@Suite
struct CaptureOriginalViewerTests {
    // MARK: 원본 보기 (CAP-09)

    @Test("CAP-09 V9 확인 카드에서 openOriginal → 열림. closeOriginal → 닫힘, 확인 카드 그대로, 큐 0장. 대조군: 카드 없을 때 열리지 않음")
    func openAndCloseOriginal() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()
        #expect(harness.model.card == .thumbnail)

        harness.model.openOriginal()

        #expect(harness.model.showsOriginal)

        harness.model.closeOriginal()

        #expect(harness.model.showsOriginal == false)
        #expect(harness.model.card == .thumbnail)
        #expect(await harness.queued().isEmpty)

        // 대조군: 카드 없음
        let emptyDirectory = UploadQueueDirectory()
        defer { emptyDirectory.tearDown() }
        let empty = ConfirmCardHarness(directory: emptyDirectory, scores: [0.8])
        await empty.model.onAppear()
        #expect(empty.model.card == nil)

        empty.model.openOriginal()

        #expect(empty.model.showsOriginal == false)
    }

    @Test("CAP-09 V10 원본 보기에서 다음 쪽 → 큐 1장, 닫힘, 카드 없음, 닫기 0번 / 다시 찍기 → 큐 0장, 닫힘 / 완료 → 큐 1장, 닫힘, 닫기 1번")
    func originalButtonsActLikeCard() async throws {
        // 다음 쪽
        let nextDirectory = UploadQueueDirectory()
        defer { nextDirectory.tearDown() }
        let next = ConfirmCardHarness(directory: nextDirectory, scores: [0.8])
        await next.openAndShoot()
        next.model.openOriginal()
        #expect(next.model.showsOriginal)

        await next.model.saveAndNext()

        #expect(await next.queued().count == 1)
        #expect(next.model.showsOriginal == false)
        #expect(next.model.card == nil)
        #expect(next.recorder.closeCount == 0)

        // 다시 찍기
        let retakeDirectory = UploadQueueDirectory()
        defer { retakeDirectory.tearDown() }
        let retaken = ConfirmCardHarness(directory: retakeDirectory, scores: [0.8])
        await retaken.openAndShoot()
        retaken.model.openOriginal()
        #expect(retaken.model.showsOriginal)

        retaken.model.retake()

        #expect(await retaken.queued().isEmpty)
        #expect(retaken.model.showsOriginal == false)
        #expect(retaken.model.card == nil)

        // 완료
        let finishDirectory = UploadQueueDirectory()
        defer { finishDirectory.tearDown() }
        let finish = ConfirmCardHarness(directory: finishDirectory, scores: [0.8])
        await finish.openAndShoot()
        finish.model.openOriginal()
        #expect(finish.model.showsOriginal)

        await finish.model.saveAndFinish()

        #expect(await finish.queued().count == 1)
        #expect(finish.model.showsOriginal == false)
        #expect(finish.recorder.closeCount == 1)
    }

    // MARK: 원본 보기에서 저장 실패 (CAP-09)

    @Test("CAP-09 V21 원본 보기에서 쓰기 실패 큐로 완료 → 열린 채, 확인 카드, \"사진을 저장하지 못했어요\", 닫기 0번. 대조군: 쓰기 성공 → 닫힘, 큐 1장, 닫기 1번")
    func originalStaysOpenOnSaveFailure() async throws {
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let harness = ConfirmCardHarness(directory: directory, scores: [0.8])
        await harness.openAndShoot()
        harness.model.openOriginal()
        #expect(harness.model.showsOriginal)
        try harness.blockQueueWrites()

        await harness.model.saveAndFinish()

        #expect(harness.model.showsOriginal)
        #expect(harness.model.card == .thumbnail)
        #expect((["사진을 저장하지 못했어요", "사진을 저장하지 못했어요. 다시 해 주세요"] as [String?]).contains(harness.model.message))
        #expect(harness.recorder.closeCount == 0)

        // 대조군: 다음에 쓰기가 성공
        try harness.unblockQueueWrites()

        await harness.model.saveAndFinish()

        #expect(harness.model.showsOriginal == false)
        #expect(await harness.queued().count == 1)
        #expect(harness.recorder.closeCount == 1)
    }

    // MARK: 개인정보 (CAP-01)

    private static let ocrText = "원본 보기 기기 OCR 문장 15"

    /// 이 프로세스가 `since` 뒤로 남긴 앱 로그(subsystem `com.chaekmeokja.app`). "<category>: <글>".
    private static func appLogs(since date: Date) throws -> [String] {
        let store = try OSLogStore(scope: .currentProcessIdentifier)
        let entries = try store.getEntries(at: store.position(date: date))
        return entries.compactMap { $0 as? OSLogEntryLog }
            .filter { $0.subsystem == "com.chaekmeokja.app" }
            .map { "\($0.category): \($0.composedMessage)" }
    }

    @Test(
        "CAP-01 V15 V2·V3·V7 뒤와 원본 보기(V9)에서 모델·큐 로그와 String(describing:) → JPEG, 경로, OCR 글 없음. 대조군: V7 뒤 로그에 \"저장하지 못\""
    )
    func captureValuesHaveNoSecrets() async throws {
        let startedAt = Date().addingTimeInterval(-1)
        var texts: [String] = []
        var secrets: [String] = [Self.ocrText]
        let jpeg = try #require(UploadOcrFixtures.jpeg(width: 400, height: 300))
        secrets += OriginalSecretHarness.jpegForms(jpeg)

        // V2: 확인 카드 → 완료
        let finishDirectory = UploadQueueDirectory()
        defer { finishDirectory.tearDown() }
        let finish = OriginalSecretHarness(directory: finishDirectory, jpeg: jpeg, ocrText: Self.ocrText)
        await finish.openAndShoot()
        try #require(finish.model.card == .thumbnail)
        try #require(finish.model.cardImage == jpeg)
        texts += finish.modelTexts()
        await finish.model.saveAndFinish()
        try #require(await finish.queued().count == 1)
        try #require(finish.recorder.closeCount == 1)
        try #require(UploadOcrFixtures.ocrFiles(under: finishDirectory.url).isEmpty == false)
        texts += finish.modelTexts()
        texts += await finish.queueTexts()
        secrets += await finish.pathSecrets()

        // V3: 다음 쪽 두 번
        let nextDirectory = UploadQueueDirectory()
        defer { nextDirectory.tearDown() }
        let next = OriginalSecretHarness(directory: nextDirectory, jpeg: jpeg, ocrText: Self.ocrText)
        await next.openAndShoot()
        await next.model.saveAndNext()
        await next.model.shutter(CaptureFixtures.raw)
        await next.model.saveAndNext()
        try #require(await next.queued().count == 2)
        try #require(next.recorder.closeCount == 0)
        texts += next.modelTexts()
        texts += await next.queueTexts()
        secrets += await next.pathSecrets()

        // V7: 쓰기 실패 큐에서 완료
        let failDirectory = UploadQueueDirectory()
        defer { failDirectory.tearDown() }
        let failing = OriginalSecretHarness(directory: failDirectory, jpeg: jpeg, ocrText: Self.ocrText)
        await failing.openAndShoot()
        try failing.blockQueueWrites()
        await failing.model.saveAndFinish()
        try #require((["사진을 저장하지 못했어요", "사진을 저장하지 못했어요. 다시 해 주세요"] as [String?]).contains(failing.model.message))
        try #require(failing.model.card == .thumbnail)
        texts += failing.modelTexts()
        texts += await failing.queueTexts()
        secrets += await failing.pathSecrets()

        // V9: 원본 보기가 열린 상태
        let openDirectory = UploadQueueDirectory()
        defer { openDirectory.tearDown() }
        let opened = OriginalSecretHarness(directory: openDirectory, jpeg: jpeg, ocrText: Self.ocrText)
        await opened.openAndShoot()
        opened.model.openOriginal()
        try #require(opened.model.showsOriginal)
        texts += opened.modelTexts()
        texts += await opened.queueTexts()
        secrets += await opened.pathSecrets()

        let leakedTexts = secrets.filter { secret in texts.contains { $0.contains(secret) } }
        #expect(leakedTexts == [])

        // 로그: 비밀 값 없음. 대조군: V7 뒤 실패 종류 "저장하지 못"
        var logs: [String] = []
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        repeat {
            logs = try Self.appLogs(since: startedAt)
            if logs.contains(where: { $0.contains("저장하지 못") }) { break }
            try await Task.sleep(for: .milliseconds(20))
        } while clock.now < deadline

        #expect(logs.contains { $0.contains("저장하지 못") })
        let leakedLogs = secrets.filter { secret in logs.contains { $0.contains(secret) } }
        #expect(leakedLogs == [])
    }
}

/// 흐림 점수 0.8로 진짜 JPEG(무늬)를 주는 전처리 가짜. 기기 OCR이 이 JPEG를 읽는다.
private final class PatternPhotoProcessor: PhotoProcessing, Sendable {
    private let jpeg: Data

    init(jpeg: Data) {
        self.jpeg = jpeg
    }

    func process(_ data: Data) async throws -> ProcessedPhoto {
        ProcessedPhoto(jpeg: jpeg, pixelWidth: 400, pixelHeight: 300, blurScore: 0.8)
    }
}

/// 기기 OCR을 붙인 큐와 `CaptureModel` 하나(보통 모드). 큐는 임시 폴더에 둔다.
@MainActor
private struct OriginalSecretHarness {
    let model: CaptureModel
    let recorder: CaptureRecorder
    let upload: UploadOcrHarness
    let directory: UploadQueueDirectory

    init(directory: UploadQueueDirectory, jpeg: Data, ocrText: String) {
        let clock = CleanupClock(CaptureFixtures.shotAt)
        let recorder = CaptureRecorder()
        let upload = UploadOcrHarness(
            directory: directory, recognizer: .fixed([UploadOcrFixtures.line(text: ocrText, y: 0.5)]))
        let config = UploadOcrFixtures.config()
        self.recorder = recorder
        self.upload = upload
        self.directory = directory
        self.model = CaptureModel(
            sessionId: UploadQueueFixtures.sessionId,
            camera: FakeCameraAccess(.authorized),
            processor: PatternPhotoProcessor(jpeg: jpeg),
            photoLibrary: CountingPhotoLibrary(),
            uploadQueue: upload.queue,
            config: { config },
            photoCount: { 0 },
            now: { clock.now },
            openURL: { url in recorder.open(url) },
            triggerUploads: { recorder.trigger() },
            onConfirmed: { recorder.confirmed() },
            onClose: { recorder.close() },
            onEndReading: { recorder.endReading() }
        )
    }

    /// JPEG 바이트가 글자로 나올 때의 모양: base64, 앞 8바이트의 16진수(소문자·대문자), 바이트 배열.
    static func jpegForms(_ jpeg: Data) -> [String] {
        let head = jpeg.prefix(8)
        let hex = head.map { String(format: "%02x", $0) }.joined()
        let bytes = head.map { String($0) }.joined(separator: ", ")
        return [
            String(jpeg.base64EncodedString().prefix(24)),
            hex,
            hex.uppercased(),
            "[\(bytes)",
        ]
    }

    func queued() async -> [PhotoMeta] {
        await upload.queue.items()
    }

    func openAndShoot() async {
        await model.onAppear()
        await model.shutter(CaptureFixtures.raw)
    }

    /// 큐의 사용자 폴더(`Photos/<userId>`)를 지우고 그 자리에 파일을 둔다. 그 뒤 사진 쓰기는 실패한다.
    func blockQueueWrites() throws {
        let userDirectory = directory.userDirectory()
        try? FileManager.default.removeItem(at: userDirectory)
        try Data("blocked".utf8).write(to: userDirectory)
    }

    /// 모델과 그 상태 값의 `String(describing:)`·`String(reflecting:)`.
    func modelTexts() -> [String] {
        [
            String(describing: model),
            String(reflecting: model),
            String(describing: model.card),
            String(describing: model.message),
        ]
    }

    /// 큐와 큐 항목(`PhotoMeta`)의 `String(describing:)`·`String(reflecting:)`.
    func queueTexts() async -> [String] {
        var texts = [String(describing: upload.queue), String(reflecting: upload.queue)]
        for meta in await queued() {
            texts.append(String(describing: meta))
            texts.append(String(reflecting: meta))
        }
        return texts
    }

    /// 파일 경로에서 세션 ID 밖의 값: 큐 뿌리 폴더 이름, 사용자 폴더 경로와 사용자 ID, 사진 파일·OCR 파일 경로.
    func pathSecrets() async -> [String] {
        var secrets = [
            directory.url.lastPathComponent,
            directory.userDirectory().path,
            "Photos/\(UploadQueueFixtures.userId)",
            UploadQueueFixtures.userId,
        ]
        for meta in await queued() {
            let photoDirectory = await upload.queue.photoDirectory(key: meta.key)
            secrets.append(photoDirectory.appendingPathComponent(UploadQueue.photoFile).path)
            secrets.append(photoDirectory.appendingPathComponent(UploadQueue.ocrFile).path)
            secrets.append("\(meta.key)/\(UploadQueue.photoFile)")
        }
        return secrets
    }
}
