import Foundation
import Testing

/// 화면 버튼이 DS 버튼을 쓰는지, 떠 있는 버튼에 큰 글자 상한이 있는지 앱 소스로 본다.
@Suite
struct DSButtonsSourceTests {
    @Test(
        "IOS-25 V10 Features 소스에 .borderedProminent 0번, .glassProminent 0번, .buttonStyle(.bordered) 0번, ConfirmButtonStyle 0번. 대조군: 같은 셈이 .buttonStyle(.glass)를 1번 이상 찾음"
    )
    func noSystemButtonStyles() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        var counts: [String: Int] = [:]
        var offenders: [String: [String]] = [:]
        let needles = [".borderedProminent", ".glassProminent", ".buttonStyle(.bordered)", "ConfirmButtonStyle"]
        let control = ".buttonStyle(.glass)"
        for file in files {
            let source = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
            for needle in needles + [control] {
                let found = Self.count(of: needle, in: source)
                counts[needle, default: 0] += found
                if found > 0 { offenders[needle, default: []].append(file.lastPathComponent) }
            }
        }

        #expect(counts[".borderedProminent", default: 0] == 0, "\(offenders[".borderedProminent", default: []])")
        #expect(counts[".glassProminent", default: 0] == 0, "\(offenders[".glassProminent", default: []])")
        #expect(
            counts[".buttonStyle(.bordered)", default: 0] == 0, "\(offenders[".buttonStyle(.bordered)", default: []])")
        #expect(counts["ConfirmButtonStyle", default: 0] == 0, "\(offenders["ConfirmButtonStyle", default: []])")
        // 대조군: 같은 셈이 원형 아이콘 버튼의 .buttonStyle(.glass)는 찾는다.
        #expect(counts[control, default: 0] >= 1)
    }

    @Test(
        "IOS-25 V12 CaptureView에 .dsSecondary(onSurface: true) 1번 이상, .environment(\\.colorScheme, .dark) 1번 이상, .dsGlass(prominent: true) 0번(위 닫기는 늘 X, CAP-10) / ReviewView에 .dsGlass(prominent: true) 1번 / SummaryView에 .dsPrimary() 1번 이상 / MySentencesView에 .dsText() 1번 이상"
    )
    func screensUseDSButtons() throws {
        let capture = Self.withoutCommentLines(try Self.appSource(named: "CaptureView.swift"))
        #expect(Self.count(of: ".dsSecondary(onSurface: true)", in: capture) >= 1)
        #expect(Self.count(of: ".environment(\\.colorScheme, .dark)", in: capture) >= 1)
        #expect(Self.count(of: ".dsGlass(prominent: true)", in: capture) == 0)

        let review = Self.withoutCommentLines(try Self.appSource(named: "ReviewView.swift"))
        #expect(Self.count(of: ".dsGlass(prominent: true)", in: review) == 1)

        let summary = Self.withoutCommentLines(try Self.appSource(named: "SummaryView.swift"))
        #expect(Self.count(of: ".dsPrimary(", in: summary) >= 1)

        let sentences = Self.withoutCommentLines(try Self.appSource(named: "MySentencesView.swift"))
        #expect(Self.count(of: ".dsText()", in: sentences) >= 1)
    }

    @Test(
        "IOS-27 V16 ReadingView에 .dynamicTypeSize(...DynamicTypeSize.accessibility1) 2번, CaptureView에 1번이고 그 1번이 var topBarContent 본문 안. 대조군: BookDetailView에 1번"
    )
    func floatingButtonsCapTextSize() throws {
        let cap = ".dynamicTypeSize(...DynamicTypeSize.accessibility1)"

        let reading = Self.withoutCommentLines(try Self.appSource(named: "ReadingView.swift"))
        #expect(Self.count(of: cap, in: reading) == 2)

        let capture = Self.withoutCommentLines(try Self.appSource(named: "CaptureView.swift"))
        #expect(Self.count(of: cap, in: capture) == 1)
        let topBar = try #require(
            Self.memberBody(startingWith: "var topBarContent", in: capture), "var topBarContent 본문을 찾지 못했다")
        #expect(Self.count(of: cap, in: topBar) == 1)

        // 대조군: 책 상세 "독서 시작"은 이미 상한이 있다.
        let detail = Self.withoutCommentLines(try Self.appSource(named: "BookDetailView.swift"))
        #expect(Self.count(of: cap, in: detail) == 1)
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

    /// `marker`가 든 첫 줄부터 다음 `private var`/`private func` 줄 앞까지.
    private static func memberBody(startingWith marker: String, in source: String) -> String? {
        let lines = source.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.contains(marker) }) else { return nil }
        var end = lines.count
        for index in (start + 1)..<lines.count
        where lines[index].contains("private var") || lines[index].contains("private func") {
            end = index
            break
        }
        return lines[start..<end].joined(separator: "\n")
    }
}
