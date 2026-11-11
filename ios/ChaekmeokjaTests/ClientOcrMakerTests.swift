import CoreGraphics
import CoreText
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers

@testable import Chaekmeokja

/// 올리는 JPEG로 clientOcr version 1 JSON을 만드는 것(CAP-07). V22만 실제 Vision, 나머지는 가짜 인식기.
@Suite
struct ClientOcrMakerTests {
    @Test(
        "CAP-07 V18 단어 하나의 상자를 인식기가 주지 않으면 → 줄 상자를 글자 수 비율로 나눈 값(워커 ocr._words와 같은 숫자) / 상자를 준 단어 → 받은 상자 그대로"
    )
    func splitsMissingWordBoxByCharacters() async throws {
        // 줄 "가나다 라마바사"(8자). Vision 좌표(원점 왼쪽 아래)로 x 0.1, y 0.75, w 0.8, h 0.05
        // → 왼쪽 위 원점으로 x 0.1, y 0.2, w 0.8, h 0.05.
        // "가나다"는 상자를 준다: Vision x 0.12, y 0.7, w 0.25, h 0.08 → 왼쪽 위 x 0.12, y 0.22, w 0.25, h 0.08.
        // "라마바사"(4번째 글자부터 4자)는 상자가 없다 → x 0.1 + 0.8×4/8 = 0.5, y 0.2, w 0.8×4/8 = 0.4, h 0.05.
        let line = RecognizedLine(
            text: "가나다 라마바사",
            confidence: 0.9,
            box: CGRect(x: 0.1, y: 0.75, width: 0.8, height: 0.05),
            words: [
                RecognizedWord(text: "가나다", box: CGRect(x: 0.12, y: 0.7, width: 0.25, height: 0.08)),
                RecognizedWord(text: "라마바사", box: nil),
            ]
        )
        let maker = ClientOcrMaker(recognizer: ClientOcrFixedRecognizer(lines: [line]))
        let jpeg = try #require(ClientOcrFixtures.blankJPEG(width: 300, height: 400))

        let made = await maker.make(jpeg: jpeg, limits: ClientOcrFixtures.serverLimits)
        let data = try #require(made)
        let json = try ClientOcrFixtures.object(data)
        let lines = try #require(json["lines"] as? [[String: Any]])
        let madeLine = try #require(lines.first { ($0["text"] as? String) == "가나다 라마바사" })
        let words = try #require(madeLine["words"] as? [[String: Any]])
        #expect(words.count == 2)
        #expect(words.map { $0["text"] as? String } == ["가나다", "라마바사"])

        let given = try ClientOcrFixtures.box(words[0]["box"])
        #expect(ClientOcrFixtures.close(given.x, 0.12))
        #expect(ClientOcrFixtures.close(given.y, 0.22))
        #expect(ClientOcrFixtures.close(given.w, 0.25))
        #expect(ClientOcrFixtures.close(given.h, 0.08))

        let split = try ClientOcrFixtures.box(words[1]["box"])
        #expect(ClientOcrFixtures.close(split.x, 0.5))
        #expect(ClientOcrFixtures.close(split.y, 0.2))
        #expect(ClientOcrFixtures.close(split.w, 0.4))
        #expect(ClientOcrFixtures.close(split.h, 0.05))
    }

    @Test(
        "CAP-07 V24 x 0.081234567, confidence 0.987654 → JSON에 0.0812, 0.9877(소수 4자리) / 17자리 값이 아님. x 0.99996, w 0.00004 → x 1.0, w 0.0001로 서버 규칙에 맞음 / w 0이 아님"
    )
    func roundsToFourDecimals() async throws {
        let long = RecognizedLine(
            text: "반올림",
            confidence: 0.987654,
            box: CGRect(x: 0.081234567, y: 0.5, width: 0.3, height: 0.05),
            words: [
                RecognizedWord(text: "반올림", box: CGRect(x: 0.081234567, y: 0.5, width: 0.3, height: 0.05))
            ]
        )
        let edge = RecognizedLine(
            text: "끝",
            confidence: 0.9,
            box: CGRect(x: 0.99996, y: 0.2, width: 0.00004, height: 0.05),
            words: [
                RecognizedWord(text: "끝", box: CGRect(x: 0.99996, y: 0.2, width: 0.00004, height: 0.05))
            ]
        )
        let maker = ClientOcrMaker(recognizer: ClientOcrFixedRecognizer(lines: [long, edge]))
        let jpeg = try #require(ClientOcrFixtures.blankJPEG(width: 300, height: 400))

        let made = await maker.make(jpeg: jpeg, limits: ClientOcrFixtures.serverLimits)
        let data = try #require(made)

        // JSON 글(바이트)에 4자리 값이 있고, 반올림하지 않은 값은 없다.
        let text = String(decoding: data, as: UTF8.self)
        #expect(text.contains("0.0812"))
        #expect(text.contains("0.9877"))
        #expect(!text.contains("0.08123"))
        #expect(!text.contains("0.98765"))

        let json = try ClientOcrFixtures.object(data)
        let lines = try #require(json["lines"] as? [[String: Any]])

        let rounded = try #require(lines.first { ($0["text"] as? String) == "반올림" })
        #expect(ClientOcrFixtures.number(rounded["confidence"]) == 0.9877)
        let roundedBox = try ClientOcrFixtures.box(rounded["box"])
        #expect(roundedBox.x == 0.0812)
        let roundedWords = try #require(rounded["words"] as? [[String: Any]])
        let roundedWordBox = try ClientOcrFixtures.box(roundedWords.first?["box"])
        #expect(roundedWordBox.x == 0.0812)

        let edged = try #require(lines.first { ($0["text"] as? String) == "끝" })
        let edgedWords = try #require(edged["words"] as? [[String: Any]])
        let edgeBoxes = [try ClientOcrFixtures.box(edged["box"]), try ClientOcrFixtures.box(edgedWords.first?["box"])]
        for box in edgeBoxes {
            #expect(box.x == 1.0)
            #expect(box.w == 0.0001)
            #expect(box.w != 0)
            #expect(box.w > 0)
            #expect(box.x + box.w <= 1.001)
        }
    }

    @Test(
        "CAP-07 V22 실제 Vision으로 한국어 문장 두 줄을 그린 이미지를 OCR → 만든 JSON이 서버 규칙(version 1, 0~1 상자, 단어 1개 이상, 단어 글을 이으면 줄 글)에 맞음"
    )
    func realVisionMeetsServerRules() async throws {
        let jpeg = try #require(
            ClientOcrFixtures.textJPEG(lines: ["우리는 매일 많은 글을 읽는다", "좋은 문장을 모아 둔다"]))
        let maker = ClientOcrMaker(recognizer: VisionTextRecognizer())

        let made = await maker.make(jpeg: jpeg, limits: ClientOcrFixtures.serverLimits)
        let data = try #require(made)
        let json = try ClientOcrFixtures.object(data)

        #expect(ClientOcrFixtures.integer(json["version"]) == 1)
        let engine = try #require(json["engine"] as? String)
        #expect((1...40).contains(engine.count))
        let width = try #require(ClientOcrFixtures.integer(json["imageWidth"]))
        let height = try #require(ClientOcrFixtures.integer(json["imageHeight"]))
        #expect((1...10000).contains(width))
        #expect((1...10000).contains(height))

        let lines = try #require(json["lines"] as? [[String: Any]])
        #expect(!lines.isEmpty)
        #expect(lines.count <= 300)
        for line in lines {
            let text = try #require(line["text"] as? String)
            #expect(!text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect((1...500).contains(text.count))
            let confidence = try #require(ClientOcrFixtures.number(line["confidence"]))
            #expect((0.0...1.0).contains(confidence))
            ClientOcrFixtures.expectServerBox(line["box"])

            let words = try #require(line["words"] as? [[String: Any]])
            #expect(!words.isEmpty)
            #expect(words.count <= 120)
            var wordTexts: [String] = []
            for word in words {
                let wordText = try #require(word["text"] as? String)
                #expect(!wordText.isEmpty)
                #expect(wordText.rangeOfCharacter(from: .whitespacesAndNewlines) == nil)
                wordTexts.append(wordText)
                ClientOcrFixtures.expectServerBox(word["box"])
            }
            #expect(wordTexts.joined(separator: " ") == text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
    }
}

/// 늘 같은 줄을 주는 가짜 인식기.
private struct ClientOcrFixedRecognizer: TextRecognizing {
    let lines: [RecognizedLine]

    func recognize(_ image: CGImage) async throws -> [RecognizedLine] {
        lines
    }
}

private enum ClientOcrFixtures {
    /// spec "서버 검사" 표의 상한(256KB, 줄 300, 줄당 단어 120, 줄 글 500자).
    static let serverLimits = ClientOcrLimits(
        maxBytes: 262_144, maxLines: 300, maxWordsPerLine: 120, maxLineChars: 500)

    /// 흰 바탕 JPEG.
    static func blankJPEG(width: Int, height: Int) -> Data? {
        guard let context = context(width: width, height: height) else { return nil }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        guard let image = context.makeImage() else { return nil }
        return jpeg(image)
    }

    /// 흰 바탕에 검은 한국어 글 줄을 위에서 아래로 그린 JPEG(1600×700).
    static func textJPEG(lines: [String]) -> Data? {
        let width = 1600
        let height = 700
        guard let context = context(width: width, height: height) else { return nil }
        context.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let font = CTFontCreateWithName("AppleSDGothicNeo-Bold" as CFString, 80, nil)
        let attributes: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): CGColor(gray: 0, alpha: 1),
        ]
        // CoreGraphics 원점은 왼쪽 아래라 첫 줄을 위에 둔다.
        var baseline = CGFloat(height - 220)
        for text in lines {
            let line = CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: attributes))
            context.textPosition = CGPoint(x: 100, y: baseline)
            CTLineDraw(line, context)
            baseline -= 220
        }
        guard let image = context.makeImage() else { return nil }
        return jpeg(image)
    }

    static func object(_ data: Data) throws -> [String: Any] {
        try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    /// JSON 숫자(불리언이 아닌 것) → Double.
    static func number(_ value: Any?) -> Double? {
        guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID() else { return nil }
        return number.doubleValue
    }

    /// JSON 정수 → Int. 소수가 있거나 숫자가 아니면 nil.
    static func integer(_ value: Any?) -> Int? {
        guard let double = number(value), double == double.rounded() else { return nil }
        return Int(double)
    }

    static func box(_ value: Any?) throws -> (x: Double, y: Double, w: Double, h: Double) {
        let box = try #require(value as? [String: Any])
        return (
            try #require(number(box["x"])), try #require(number(box["y"])),
            try #require(number(box["w"])), try #require(number(box["h"]))
        )
    }

    static func close(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.000_001
    }

    /// spec "서버 검사" 표의 상자 규칙: x·y·w·h 숫자, 각 0~1, w·h > 0, x + w ≤ 1, y + h ≤ 1(오차 0.001).
    static func expectServerBox(_ value: Any?, sourceLocation: SourceLocation = #_sourceLocation) {
        guard let box = value as? [String: Any] else {
            Issue.record("상자가 객체가 아님", sourceLocation: sourceLocation)
            return
        }
        let x = number(box["x"])
        let y = number(box["y"])
        let w = number(box["w"])
        let h = number(box["h"])
        #expect(x != nil && y != nil && w != nil && h != nil, sourceLocation: sourceLocation)
        guard let x, let y, let w, let h else { return }
        for value in [x, y, w, h] {
            #expect((0.0...1.0).contains(value), sourceLocation: sourceLocation)
        }
        #expect(w > 0, sourceLocation: sourceLocation)
        #expect(h > 0, sourceLocation: sourceLocation)
        #expect(x + w <= 1.001, sourceLocation: sourceLocation)
        #expect(y + h <= 1.001, sourceLocation: sourceLocation)
    }

    private static func context(width: Int, height: Int) -> CGContext? {
        CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
    }

    private static func jpeg(_ image: CGImage) -> Data? {
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}
