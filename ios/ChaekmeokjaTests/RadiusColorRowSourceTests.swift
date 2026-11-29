import Foundation
import Testing

/// 화면 소스가 모서리·색·두 줄 행에 DS 토큰을 쓰는지 앱 소스로 본다.
@Suite
struct RadiusColorRowSourceTests {
    @Test(
        "IOS-26 V13 Features 소스에서 cornerRadius: 뒤가 숫자인 곳 → 모든 파일 0번 / ReviewView photoCard 본문이 DS PhotoCell을 씀(PhotoCell( 1번, DSRadius.md 0번). 대조군: LibraryView, ActionDetailView, AgreementView 각각 DSRadius.lg 1번 이상"
    )
    func cornerRadiusUsesTokens() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        let expected: [String: Int] = [:]
        for file in files {
            let source = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
            let name = file.lastPathComponent
            #expect(
                Self.regexCount(of: "cornerRadius: [0-9]", in: source) == expected[name, default: 0],
                "\(name)의 숫자 cornerRadius 개수"
            )
        }

        let review = Self.withoutCommentLines(try Self.appSource(named: "ReviewView.swift"))
        let photoCard = try #require(Self.funcBody(startingWith: "func photoCard", in: review))
        #expect(Self.count(of: "PhotoCell(", in: photoCard) == 1)
        #expect(Self.count(of: "DSRadius.md", in: photoCard) == 0)

        // 대조군: 같은 셈이 토큰 모서리를 찾는다.
        for name in ["LibraryView.swift", "ActionDetailView.swift", "AgreementView.swift"] {
            let source = Self.withoutCommentLines(try Self.appSource(named: name))
            #expect(Self.count(of: "DSRadius.lg", in: source) >= 1, "\(name)의 DSRadius.lg")
        }
    }

    @Test(
        "IOS-26 V14 Features 소스의 시스템 색 → Color.accentColor 0번, .foregroundStyle(.secondary) 0번, .foregroundStyle(.primary) 0번, .foregroundStyle(.tertiary) 0번. 대조군: 같은 셈이 DSColor.brand, DSColor.inkSecondary를 각각 1번 이상 찾음"
    )
    func colorsUseTokens() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")
        let all =
            try files
            .map { Self.withoutCommentLines(try String(contentsOf: $0, encoding: .utf8)) }
            .joined(separator: "\n")

        #expect(Self.count(of: "Color.accentColor", in: all) == 0)
        #expect(Self.count(of: ".foregroundStyle(.secondary)", in: all) == 0)
        #expect(Self.count(of: ".foregroundStyle(.primary)", in: all) == 0)
        #expect(Self.count(of: ".foregroundStyle(.tertiary)", in: all) == 0)

        // 대조군: 같은 셈이 DS 색을 찾는다.
        #expect(Self.count(of: "DSColor.brand", in: all) >= 1)
        #expect(Self.count(of: "DSColor.inkSecondary", in: all) >= 1)
    }

    @Test(
        "IOS-26 V15 두 줄 행 → BookDetailView·SettingsView·AgreementView에 VStack(alignment: .leading, spacing: 2) 0번 / twoLineRow 본문 .font(.subheadline) 1번, .font(.footnote) 0번 / linkRow 본문 .font(.subheadline) 1번 / BookDetailView VStack(alignment: .leading, spacing: DSSpacing.s1) 2번 이상, Text(row.highlightCountText) 다음 줄 .font(.subheadline) / SettingsView VStack(alignment: .leading, spacing: DSSpacing.s1) 1번 이상, Text(email).font(.footnote) 0번. 대조군: LibraryView VStack(alignment: .leading, spacing: DSSpacing.s1) 1번 이상"
    )
    func twoLineRowsUseTokens() throws {
        let detail = Self.withoutCommentLines(try Self.appSource(named: "BookDetailView.swift"))
        let settings = Self.withoutCommentLines(try Self.appSource(named: "SettingsView.swift"))
        let agreement = Self.withoutCommentLines(try Self.appSource(named: "AgreementView.swift"))

        #expect(Self.count(of: "VStack(alignment: .leading, spacing: 2)", in: detail) == 0)
        #expect(Self.count(of: "VStack(alignment: .leading, spacing: 2)", in: settings) == 0)
        #expect(Self.count(of: "VStack(alignment: .leading, spacing: 2)", in: agreement) == 0)

        let twoLineRow = try #require(Self.funcBody(startingWith: "func twoLineRow", in: detail))
        #expect(Self.count(of: ".font(.subheadline)", in: twoLineRow) == 1)
        #expect(Self.count(of: ".font(.footnote)", in: twoLineRow) == 0)

        // linkRow는 2026-11-13-user-ai-consent에서 지운다(AI 처리 줄 설명이 .subheadline). 옛 화면과 새 화면을 둘 다 받는다.
        if let linkRow = Self.funcBody(startingWith: "func linkRow", in: agreement) {
            #expect(Self.count(of: ".font(.subheadline)", in: linkRow) == 1)
        } else {
            // SEO-205: 가입 동의 화면은 글꼴을 직접 고르지 않고 글자 역할을 쓴다.
            #expect(Self.count(of: ".dsTextStyle(", in: agreement) >= 1)
        }

        #expect(Self.count(of: "VStack(alignment: .leading, spacing: DSSpacing.s1)", in: detail) >= 2)
        let detailLines = detail.components(separatedBy: .newlines)
        let countLine = try #require(
            detailLines.firstIndex { $0.trimmingCharacters(in: .whitespaces) == "Text(row.highlightCountText)" }
        )
        try #require(countLine + 1 < detailLines.count)
        #expect(detailLines[countLine + 1].trimmingCharacters(in: .whitespaces) == ".font(.subheadline)")

        #expect(Self.count(of: "VStack(alignment: .leading, spacing: DSSpacing.s1)", in: settings) >= 1)
        #expect(Self.count(of: "Text(email).font(.footnote)", in: settings) == 0)

        // 대조군: 같은 셈이 서재의 토큰 간격을 찾는다.
        let library = Self.withoutCommentLines(try Self.appSource(named: "LibraryView.swift"))
        #expect(Self.count(of: "VStack(alignment: .leading, spacing: DSSpacing.s1)", in: library) >= 1)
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

    private static func regexCount(of pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// `marker`가 든 첫 줄부터 다음 `func `가 든 줄 앞까지.
    private static func funcBody(startingWith marker: String, in source: String) -> String? {
        let lines = source.components(separatedBy: .newlines)
        guard let start = lines.firstIndex(where: { $0.contains(marker) }) else { return nil }
        var end = lines.count
        for index in (start + 1)..<lines.count where lines[index].contains("func ") {
            end = index
            break
        }
        return lines[start..<end].joined(separator: "\n")
    }
}
