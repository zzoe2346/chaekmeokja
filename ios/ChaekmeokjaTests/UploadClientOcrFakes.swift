import APIClient
import CoreGraphics
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 찍은 사진마다 기기 OCR 결과를 붙여 등록하는 테스트(CAP-07)가 쓰는 가짜와 도우미.

/// 인식기가 받은 이미지의 픽셀 크기.
struct UploadOcrImageSize: Sendable, Equatable {
    let width: Int
    let height: Int
}

/// 가짜 인식기가 내는 오류.
struct UploadOcrRecognizerError: Error {}

/// 가짜 인식기. 받은 이미지 크기를 남기고, `reply`가 준 줄을 돌려준다(`reply`가 던지면 그대로 던진다).
final class UploadOcrRecognizer: TextRecognizing, Sendable {
    private let reply: @Sendable (_ call: Int) throws -> [RecognizedLine]
    private let sizes = Mutex<[UploadOcrImageSize]>([])

    /// `call`: 몇 번째 호출인지(1부터).
    init(reply: @escaping @Sendable (_ call: Int) throws -> [RecognizedLine]) {
        self.reply = reply
    }

    /// 부를 때마다 글이 다른 줄 하나("호출 N 문장"). 같은 사진을 다시 OCR하면 결과가 달라진다.
    static func numbered() -> UploadOcrRecognizer {
        UploadOcrRecognizer { call in [UploadOcrFixtures.line(text: "호출 \(call) 문장", y: 0.5)] }
    }

    /// 늘 같은 줄.
    static func fixed(_ lines: [RecognizedLine]) -> UploadOcrRecognizer {
        UploadOcrRecognizer { _ in lines }
    }

    /// `recognize(_:)`가 불린 횟수.
    var callCount: Int {
        sizes.withLock { $0.count }
    }

    /// 받은 이미지 크기, 받은 순서대로.
    var receivedSizes: [UploadOcrImageSize] {
        sizes.withLock { $0 }
    }

    func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
        let call = sizes.withLock { sizes -> Int in
            sizes.append(UploadOcrImageSize(width: image.width, height: image.height))
            return sizes.count
        }
        return try reply(call)
    }
}

/// 기기 OCR을 붙인 업로드 큐와 그 가짜.
struct UploadOcrHarness {
    let directory: UploadQueueDirectory
    let api: FakePhotoUploadAPI
    let uploader: FakeBackgroundUploader
    let recognizer: UploadOcrRecognizer
    let queue: UploadQueue

    init(
        directory: UploadQueueDirectory,
        recognizer: UploadOcrRecognizer,
        api: FakePhotoUploadAPI = FakePhotoUploadAPI(),
        uploader: FakeBackgroundUploader = FakeBackgroundUploader()
    ) {
        self.directory = directory
        self.api = api
        self.uploader = uploader
        self.recognizer = recognizer
        self.queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: api,
            uploader: uploader,
            ocr: ClientOcrMaker(recognizer: recognizer),
            now: { UploadQueueFixtures.now }
        )
    }

    /// 같은 폴더·사용자로 큐를 새로 만든다(앱 다시 켜기). 인식기와 가짜도 새것.
    func reopened(recognizer: UploadOcrRecognizer) -> UploadOcrHarness {
        UploadOcrHarness(directory: directory, recognizer: recognizer)
    }

    /// 확정 1장. 상한은 spec "서버 검사" 표의 숫자.
    func enqueue(
        jpeg: Data,
        shotOrder: Int = 1,
        replacesPhotoId: String? = nil,
        limits: ClientOcrLimits? = UploadOcrFixtures.serverLimits
    ) async throws -> PhotoMeta {
        try await queue.enqueue(
            sessionId: UploadQueueFixtures.sessionId,
            jpeg: jpeg,
            shotOrder: shotOrder,
            blurScore: 0.8,
            replacesPhotoId: replacesPhotoId,
            clientOcrLimits: limits
        )
    }

    /// 그 키의 PUT을 끝내고 큐에 알린다.
    func finishUpload(key: String, succeeded: Bool) async {
        uploader.finish(key: key)
        await queue.uploadFinished(key: key, succeeded: succeeded)
    }

    /// 큐가 가진 그 키의 항목.
    func item(_ key: String) async -> PhotoMeta? {
        await queue.items().first { $0.key == key }
    }

    /// 사진 폴더 안 `ocr.json`.
    func ocrFile(key: String) async -> URL {
        await queue.photoDirectory(key: key).appendingPathComponent(UploadOcrFixtures.ocrFileName)
    }
}

enum UploadOcrFixtures {
    static let ocrFileName = "ocr.json"

    /// spec "서버 검사" 표의 상한(256KB, 줄 300, 줄당 단어 120, 줄 글 500자).
    static let serverLimits = ClientOcrLimits(
        maxBytes: 262_144, maxLines: 300, maxWordsPerLine: 120, maxLineChars: 500)

    /// 상한 넷이 spec 숫자인 app-config. 흐림 기준은 없어(흐림 카드 없음) 셔터 뒤 늘 썸네일 카드.
    static func config() -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            thumbnailSeconds: 2.5,
            maxPhotosPerSession: 50,
            photoClientOcrMaxBytes: 262_144,
            photoClientOcrMaxLines: 300,
            photoClientOcrMaxWordsPerLine: 120,
            photoClientOcrMaxLineChars: 500
        )
    }

    /// 줄 하나. Vision 좌표(원점 왼쪽 아래)로 x 0.1, 너비 0.8. 단어는 줄 글을 공백으로 나눈 것, 단어 상자는 주지 않는다.
    static func line(text: String, y: Double, height: Double = 0.02) -> RecognizedLine {
        RecognizedLine(
            text: text,
            confidence: 0.95,
            box: CGRect(x: 0.1, y: y, width: 0.8, height: height),
            words: text.split(separator: " ").map { RecognizedWord(text: String($0), box: nil) }
        )
    }

    /// 겹치지 않게 위아래로 놓은 줄 `count`개("줄 1", "줄 2", …).
    static func lines(count: Int) -> [RecognizedLine] {
        (0..<count).map { index in
            line(text: "줄 \(index + 1)", y: 0.001 + Double(index) * 0.003, height: 0.002)
        }
    }

    /// 무늬를 그린 JPEG.
    static func jpeg(width: Int, height: Int) -> Data? {
        guard let image = PhotoProcessingFixtures.pattern(width: width, height: height) else { return nil }
        return PhotoProcessingFixtures.encode(image, as: .jpeg)
    }

    static func object(_ data: Data?) throws -> [String: Any] {
        let data = try requireData(data)
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        return object
    }

    /// JSON 숫자(불리언이 아닌 것) → Double.
    static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }

    /// 줄의 `box.y`.
    static func boxY(_ line: [String: Any]?) -> Double? {
        number((line?["box"] as? [String: Any])?["y"])
    }

    /// 그 글을 가진 줄.
    static func line(_ text: String, in object: [String: Any]) -> [String: Any]? {
        (object["lines"] as? [[String: Any]])?.first { ($0["text"] as? String) == text }
    }

    /// 폴더 아래 어디든 이름이 `ocr.json`으로 끝나는 파일.
    static func ocrFiles(under directory: URL) -> [URL] {
        guard let enumerator = FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil)
        else { return [] }
        var found: [URL] = []
        for case let url as URL in enumerator where url.lastPathComponent.hasSuffix(ocrFileName) {
            found.append(url)
        }
        return found
    }

    private static func requireData(_ data: Data?) throws -> Data {
        guard let data else { throw CocoaError(.fileReadNoSuchFile) }
        return data
    }
}
