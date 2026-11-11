import APIClient
import CoreGraphics
import Foundation
import ImageIO
import Vision

/// Vision이 준 단어. 좌표는 Vision 정규화(0~1, 원점 왼쪽 아래). 상자를 못 받으면 nil.
struct RecognizedWord: Sendable, Equatable {
    var text: String
    var box: CGRect?
}

/// Vision이 준 줄. `words`는 줄 글을 공백으로 나눈 순서 그대로.
struct RecognizedLine: Sendable, Equatable {
    var text: String
    var confidence: Double
    var box: CGRect
    var words: [RecognizedWord]
}

/// 글자 인식. 진짜는 `VisionTextRecognizer`.
protocol TextRecognizing: Sendable {
    func recognize(_ image: CGImage) async throws -> [RecognizedLine]
}

/// Apple Vision 글자 인식. 워커 `analysis/ocr.py`와 같은 설정(accurate, ko-KR·en-US, 언어 보정).
struct VisionTextRecognizer: TextRecognizing {
    func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.recognitionLanguages = [Locale.Language(identifier: "ko-KR"), Locale.Language(identifier: "en-US")]
        request.usesLanguageCorrection = true
        let observations = try await request.perform(on: image)
        return observations.compactMap { observation -> RecognizedLine? in
            guard let candidate = observation.topCandidates(1).first else { return nil }
            let text = candidate.string
            guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            // `accurate`의 범위 상자는 단어 단위다. 못 받으면 nil로 두고 `ClientOcrMaker`가 글자 수로 나눈다.
            let words = text.split(whereSeparator: \.isWhitespace).map { word in
                RecognizedWord(
                    text: String(word),
                    box: candidate.boundingBox(for: word.startIndex..<word.endIndex)?.boundingBox.cgRect
                )
            }
            return RecognizedLine(
                text: text,
                confidence: Double(candidate.confidence),
                box: observation.boundingBox.cgRect,
                words: words
            )
        }
    }
}

/// 서버 상한(`GET /app-config`의 `photoClientOcr*`). 넘으면 `clientOcr`를 보내지 않는다(등록이 422로 막히지 않게).
struct ClientOcrLimits: Sendable, Equatable {
    var maxBytes: Int
    var maxLines: Int
    var maxWordsPerLine: Int
    var maxLineChars: Int
}

extension AppConfig {
    /// app-config의 `photoClientOcr*` 넷. 하나라도 없으면(옛 서버, 옛 캐시) nil이고, 그때는 `clientOcr`를 보내지 않는다.
    var clientOcrLimits: ClientOcrLimits? {
        guard let maxBytes = photoClientOcrMaxBytes, let maxLines = photoClientOcrMaxLines,
            let maxWordsPerLine = photoClientOcrMaxWordsPerLine, let maxLineChars = photoClientOcrMaxLineChars
        else { return nil }
        return ClientOcrLimits(
            maxBytes: maxBytes, maxLines: maxLines, maxWordsPerLine: maxWordsPerLine, maxLineChars: maxLineChars)
    }
}

/// 올리는 JPEG → `clientOcr` version 1 JSON(docs/work/2026-11-11-worker-device-ocr/spec.md "앱 (CAP-07)").
///
/// 좌표는 왼쪽 위 원점, 소수 4자리. 글은 로그에 남기지 않는다.
struct ClientOcrMaker: Sendable {
    static let version = 1
    static let engine = "apple-vision"
    /// 소수 4자리. 2048px에서 0.0001은 약 0.2픽셀이다.
    static let scale = 10_000.0
    static let smallest = 0.0001

    private let recognizer: any TextRecognizing

    init(recognizer: any TextRecognizing) {
        self.recognizer = recognizer
    }

    /// JPEG를 디코딩해 인식기에 넘기고 JSON을 만든다. 인식기 오류, 줄 0개, 상한 초과, JPEG를 못 읽으면 nil.
    func make(jpeg: Data, limits: ClientOcrLimits) async -> Data? {
        guard let source = CGImageSourceCreateWithData(jpeg as CFData, nil),
            let image = CGImageSourceCreateImageAtIndex(source, 0, nil)
        else { return nil }
        guard let recognized = try? await recognizer.recognize(image), !recognized.isEmpty else { return nil }
        let lines = recognized.compactMap(Self.line)
        guard !lines.isEmpty, lines.count <= limits.maxLines,
            lines.allSatisfy({
                $0.words.count <= limits.maxWordsPerLine && $0.text.unicodeScalars.count <= limits.maxLineChars
            })
        else { return nil }
        let body = Body(
            version: Self.version,
            engine: Self.engine,
            imageWidth: image.width,
            imageHeight: image.height,
            lines: lines
        )
        guard let data = try? Self.encoder.encode(body), data.count <= limits.maxBytes else { return nil }
        return data
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return encoder
    }()

    /// 줄 하나. 글은 단어를 공백 하나로 이은 것, 단어가 없으면 nil.
    ///
    /// 워커는 "단어 글을 공백 하나로 이으면 줄 글"이 아니면 결과를 버린다. Vision 줄 글에 공백이 겹치거나 탭이 있어도 맞게 한다.
    private static func line(_ recognized: RecognizedLine) -> Line? {
        let text = recognized.words.map(\.text).joined(separator: " ")
        guard !recognized.words.isEmpty, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let lineBox = topLeft(recognized.box)
        // 워커 `ocr._words`처럼 줄 글(앞뒤 공백 포함) 안의 단어 위치를 글자 수로 센다.
        let scalars = Array(recognized.text.unicodeScalars)
        let total = Double(max(scalars.count, 1))
        var position = 0
        var words: [Word] = []
        for word in recognized.words {
            let wordScalars = Array(word.text.unicodeScalars)
            let start = firstIndex(of: wordScalars, in: scalars, from: position) ?? position
            position = start + wordScalars.count
            let box: CGRect
            if let given = word.box, given.width > 0 {
                box = topLeft(given)
            } else {
                box = CGRect(
                    x: lineBox.minX + lineBox.width * Double(start) / total,
                    y: lineBox.minY,
                    width: lineBox.width * Double(wordScalars.count) / total,
                    height: lineBox.height
                )
            }
            words.append(Word(text: word.text, box: rounded(box)))
        }
        return Line(text: text, confidence: round(clamp(recognized.confidence)), box: rounded(lineBox), words: words)
    }

    /// Vision(원점 왼쪽 아래) → 왼쪽 위 원점.
    private static func topLeft(_ rect: CGRect) -> CGRect {
        CGRect(x: rect.minX, y: 1 - rect.minY - rect.height, width: rect.width, height: rect.height)
    }

    /// 소수 4자리, 0~1 안. 너비·높이는 0이 되지 않고 `x + w`가 1을 넘지 않게(서버는 `w`·`h` > 0, 합 오차 0.001).
    private static func rounded(_ rect: CGRect) -> Box {
        let x = round(clamp(rect.minX))
        let y = round(clamp(rect.minY))
        let w = max(smallest, min(round(clamp(rect.width)), round(1 - x)))
        let h = max(smallest, min(round(clamp(rect.height)), round(1 - y)))
        return Box(x: x, y: y, w: w, h: h)
    }

    private static func round(_ value: Double) -> Double {
        (value * scale).rounded() / scale
    }

    private static func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }

    private static func firstIndex(of word: [Unicode.Scalar], in text: [Unicode.Scalar], from: Int) -> Int? {
        guard !word.isEmpty, text.count >= word.count, from <= text.count - word.count else { return nil }
        for start in from...(text.count - word.count) where Array(text[start..<(start + word.count)]) == word {
            return start
        }
        return nil
    }

    private struct Body: Encodable {
        var version: Int
        var engine: String
        var imageWidth: Int
        var imageHeight: Int
        var lines: [Line]
    }

    private struct Line: Encodable {
        var text: String
        var confidence: Double
        var box: Box
        var words: [Word]
    }

    private struct Word: Encodable {
        var text: String
        var box: Box
    }

    private struct Box: Encodable {
        var x: Double
        var y: Double
        var w: Double
        var h: Double
    }
}
