import Foundation
import Testing

/// 화면 문구 끝 마침표(화면 문구 정리 V18, V20). 소스를 읽어 센다.
@Suite
struct PeriodSourceTests {
    @Test(
        "MY-09 V18 앱과 DesignSystem 소스(Gallery 빼고)의 주석 밖 줄에 한글 뒤 마침표로 끝나는 문자열 0번. 대조군: 같은 셈이 어떻게 할까요?\" 1번, Gallery를 넣으면 1번 이상"
    )
    func noTrailingPeriodInStrings() throws {
        let lines = try Self.scopeLines(includingGallery: false)
        try #require(!lines.isEmpty, "소스 줄을 찾지 못했다")

        let offenders = try lines.filter { try Self.periodMatches(in: $0.line) > 0 }.map { "\($0.file): \($0.line)" }
        #expect(offenders.isEmpty, "한글 뒤 마침표로 끝나는 문자열: \(offenders)")

        // 대조군: 같은 셈이 물음표로 끝나는 문자열은 찾는다.
        let questions = lines.map { Self.count(of: "어떻게 할까요?\"", in: $0.line) }.reduce(0, +)
        #expect(questions == 1)

        // 대조군: Gallery를 넣으면 찾는다.
        let withGallery = try Self.scopeLines(includingGallery: true)
        let galleryMatches = try withGallery.map { try Self.periodMatches(in: $0.line) }.reduce(0, +)
        #expect(galleryMatches >= 1)
    }

    @Test(
        "IOS-17 V20 뷰 문구 전문: UpdateRequiredView, DeleteReasonView, ReviewView 2번, AgreementView 2줄, ActionDetailView, SettingsView에 끝 마침표 없는 문구"
    )
    func viewSentencesWithoutTrailingPeriod() throws {
        let update = try Self.appSource(named: "UpdateRequiredView.swift")
        #expect(Self.count(of: "\"이 버전은 더 이상 쓸 수 없어요. 남긴 문장과 해보기는 그대로 있어요\"", in: update) == 1)

        let deleteReason = try Self.appSource(named: "DeleteReasonView.swift")
        #expect(Self.count(of: "\"계정을 지우면 남긴 문장, 찍은 사진, 해보기가 모두 지워지고 되돌릴 수 없어요\"", in: deleteReason) == 1)

        let review = try Self.appSource(named: "ReviewView.swift")
        #expect(Self.count(of: "Text(\"이 사진에서 남길 문장에서 빠져요\")", in: review) == 2)

        let agreement = try Self.appSource(named: "AgreementView.swift")
        // 동의 화면은 2026-11-13-user-ai-consent에서 바뀐다. 옛 화면과 새 화면을 둘 다 받고, 새 문구는 그 폴더 V17이 본다.
        let oldIntro = Self.count(of: "\"책먹자를 쓰려면 아래 내용을 확인해 주세요\"", in: agreement)
        let newIntro = Self.count(of: "\"책먹자를 쓰려면 아래 내용에 동의해 주세요\"", in: agreement)
        #expect(oldIntro + newIntro == 1)
        #expect(Self.count(of: "\"시작하기를 누르면 위 약관과 처리방침을 확인한 것으로 봐요\"", in: agreement) == oldIntro)

        let actionDetail = try Self.appSource(named: "ActionDetailView.swift")
        #expect(Self.count(of: "\"해볼 것과 해본 것 목록에서 빠져요\"", in: actionDetail) == 1)

        let settings = try Self.appSource(named: "SettingsView.swift")
        #expect(Self.count(of: "\"다시 로그인하면 남긴 문장을 그대로 볼 수 있어요\"", in: settings) == 1)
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

    /// 앱 소스에서 이름이 `name`인 파일 하나를 읽고 주석 줄을 뺀다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        let source = try String(contentsOf: matches[0], encoding: .utf8)
        return codeLines(source).joined(separator: "\n")
    }

    /// `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 주석 밖 줄. `includingGallery`가 거짓이면 `Gallery/` 폴더를 뺀다.
    private static func scopeLines(includingGallery: Bool) throws -> [(file: String, line: String)] {
        var files = try swiftFiles(in: "Chaekmeokja") + swiftFiles(in: "Packages/DesignSystem/Sources")
        if !includingGallery {
            files = files.filter { !$0.pathComponents.contains("Gallery") }
        }
        var result: [(file: String, line: String)] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for line in codeLines(source) {
                result.append((file: file.lastPathComponent, line: line))
            }
        }
        return result
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀 줄들.
    private static func codeLines(_ source: String) -> [String] {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
    }

    /// 한 줄에서 `[가-힣]\."`가 맞는 수.
    private static func periodMatches(in line: String) throws -> Int {
        let pattern = try NSRegularExpression(pattern: "[가-힣]\\.\"")
        return pattern.numberOfMatches(in: line, range: NSRange(line.startIndex..., in: line))
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
