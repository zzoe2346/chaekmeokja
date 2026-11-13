import Foundation
import Testing

@testable import Chaekmeokja

/// S06 촬영 흐림 카드가 DS WarningCard로 바뀌는지 소스로 보고, 흐림 판정 모델 동작은 그대로인지 본다.
@MainActor
@Suite
struct CaptureBlurWarningCardTests {
    @Test(
        "CAP-03 V3 CaptureView에 WarningCard( 1번, kind: .blurry 1번, onPrimary: { model.retake() } 1번, 호출 본문에 useAnyway() 1번, \"흐리게 찍혔어요\" 0번, blurCard 0번. 대조군: 흐림 점수 0.29(기준 0.3) → 흐림 카드, 0.3 → 썸네일 카드"
    )
    func captureUsesWarningCard() async throws {
        let capture = Self.withoutCommentLines(try Self.appSource(named: "CaptureView.swift"))
        #expect(Self.count(of: "WarningCard(", in: capture) == 1)
        #expect(Self.count(of: "kind: .blurry", in: capture) == 1)
        #expect(Self.count(of: "onPrimary: { model.retake() }", in: capture) == 1)
        #expect(Self.count(of: "\"흐리게 찍혔어요\"", in: capture) == 0)
        #expect(Self.count(of: "blurCard", in: capture) == 0)

        let call = try #require(Self.callBody(of: "WarningCard(", in: capture), "WarningCard( 호출 본문을 찾지 못했다")
        #expect(Self.count(of: "useAnyway()", in: call) == 1)

        // 대조군: 흐림 판정 모델 동작은 그대로다.
        let blurryDirectory = UploadQueueDirectory()
        defer { blurryDirectory.tearDown() }
        let blurry = CaptureHarness(
            directory: blurryDirectory, scores: [0.29], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await blurry.model.onAppear()
        await blurry.model.shutter(CaptureFixtures.raw)
        #expect(blurry.model.card == .blur)

        let edgeDirectory = UploadQueueDirectory()
        defer { edgeDirectory.tearDown() }
        let edge = CaptureHarness(
            directory: edgeDirectory, scores: [0.3], config: CaptureFixtures.config(blurWarnBelow: 0.3))
        await edge.model.onAppear()
        await edge.model.shutter(CaptureFixtures.raw)
        #expect(edge.model.card == .thumbnail)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 `folder`의 `.swift` 파일(아래 폴더 포함).
    private static func swiftFiles(in folder: String) throws -> [URL] {
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// `ios/Chaekmeokja/Features`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja/Features").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 처음 나온 `opening`(끝이 `(`)의 여는 괄호부터 짝 닫는 괄호까지. 문자열 리터럴 안의 괄호는 세지 않는다.
    private static func callBody(of opening: String, in source: String) -> String? {
        guard let start = source.range(of: opening) else { return nil }
        let chars = Array(source[source.index(before: start.upperBound)...])
        var depth = 0
        var inString = false
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else if char == "\"" {
                inString = true
            } else if char == "(" {
                depth += 1
            } else if char == ")" {
                depth -= 1
                if depth == 0 { return String(chars[0...index]) }
            }
            index += 1
        }
        return nil
    }
}
