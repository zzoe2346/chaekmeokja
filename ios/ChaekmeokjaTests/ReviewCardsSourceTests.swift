import Foundation
import Testing

@Suite
struct ReviewCardsSourceTests {
    @Test(
        "REV-08 V2 ReviewView에 WarningCard( 1번, kind: .unreadable 1번, 직접 입력 한도 끄기 1번, 직접 그린 \"글자를 잘 읽지 못했어요\" 0번, 호출 본문에 model.retake()·model.skip() 각 1번, DS WarningCard에 .disabled( 1번 이상. 대조군: manualInputButton 1번 이상"
    )
    func reviewUsesWarningCard() throws {
        let review = Self.withoutCommentLines(try Self.appSource(named: "ReviewView.swift"))
        #expect(Self.count(of: "WarningCard(", in: review) == 1)
        #expect(Self.count(of: "kind: .unreadable", in: review) == 1)
        #expect(
            Self.count(of: "disabledSecondaries: model.canAddManualText ? [] : [.typeManually]", in: review) == 1)
        #expect(Self.count(of: "\"글자를 잘 읽지 못했어요\"", in: review) == 0)

        let call = try #require(Self.callBody(of: "WarningCard(", in: review), "WarningCard( 호출 본문을 찾지 못했다")
        #expect(Self.count(of: "model.retake()", in: call) == 1)
        #expect(Self.count(of: "model.skip()", in: call) == 1)

        let card = Self.withoutCommentLines(
            try String(
                contentsOf: Self.iosRoot.appendingPathComponent(
                    "Packages/DesignSystem/Sources/DesignSystem/Components/WarningCard.swift"),
                encoding: .utf8))
        #expect(Self.count(of: ".disabled(", in: card) >= 1)

        // 대조군: 직접 입력 버튼은 카드 아래 줄에서 그대로 쓴다.
        #expect(Self.count(of: "manualInputButton", in: review) >= 1)
    }

    @Test(
        "REV-01 V5 ReviewView에 ProgressBanner( 1번, model.progressText 0번. 대조군: uploadBannerText 1번 이상"
    )
    func reviewUsesProgressBanner() throws {
        let review = Self.withoutCommentLines(try Self.appSource(named: "ReviewView.swift"))
        #expect(Self.count(of: "ProgressBanner(", in: review) == 1)
        #expect(Self.count(of: "model.progressText", in: review) == 0)
        // 대조군: 업로드 띠는 그대로 있다.
        #expect(Self.count(of: "uploadBannerText", in: review) >= 1)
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
