import Foundation
import Testing

/// 종이색 바탕·카드 그림자·시스템 색 금지를 앱과 DesignSystem 소스(주석 뺌)로 본다(SEO-249).
@Suite
struct PaperBackgroundSourceTests {
    private static let featuresFolder = "Chaekmeokja/Features"
    private static let componentsFolder = "Packages/DesignSystem/Sources/DesignSystem/Components"

    @Test(
        "SEO-249 V6 Features/에서 List { 나 Form { 가 있는 파일 → 모두 .dsListBackground() 1번 이상. 대조군: 같은 셈이 BookPickerSheet·MySentencesView·ActionListView·SettingsView·BookDetailView·HighlightDetailView를 List 화면으로 찾음"
    )
    func listScreensUsePaperBackground() throws {
        let files = try Self.swiftFiles(in: Self.featuresFolder)
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var listFiles: [String] = []
        var offenders: [String] = []
        for file in files {
            let source = Self.withoutComments(try String(contentsOf: file, encoding: .utf8))
            guard !Self.listMatches(in: source).isEmpty else { continue }
            listFiles.append(file.lastPathComponent)
            if Self.matches(of: #"\.dsListBackground\(\s*\)"#, in: source).isEmpty {
                offenders.append(file.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, ".dsListBackground()가 없는 List·Form 화면 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 셈이 책 고르기·문장·해보기·설정·상세의 List 화면을 실제로 찾는다.
        let expected = [
            "BookPickerSheet.swift", "MySentencesView.swift", "ActionListView.swift", "SettingsView.swift",
            "BookDetailView.swift", "HighlightDetailView.swift",
        ]
        for name in expected {
            #expect(listFiles.contains(name), "\(name)을 List 화면으로 찾지 못했다: \(listFiles)")
        }
    }

    @Test(
        "SEO-249 V7 DesignSystem Components·Features/에서 surface를 DSRadius.lg 모서리로 깐 카드 파일과 TodaySentenceCard → 모두 .dsCardShadow() 1번 이상. 대조군: 같은 셈이 SentenceCard·ActionCard·FeelingSummary·ActionDetailView·ReviewCardView·AgreementView를 카드로 찾음"
    )
    func cardSurfacesUseCardShadow() throws {
        let files = try Self.swiftFiles(in: Self.componentsFolder) + Self.swiftFiles(in: Self.featuresFolder)
        #expect(files.count >= 40, "Components·Features 아래 .swift를 읽지 못했다: \(files.count)개")

        var cardFiles: [String] = []
        var offenders: [String] = []
        for file in files {
            let source = Self.withoutComments(try String(contentsOf: file, encoding: .utf8))
            guard !Self.cardSurfaceMatches(in: source).isEmpty else { continue }
            cardFiles.append(file.lastPathComponent)
            if Self.cardShadowCount(in: source) == 0 {
                offenders.append(file.lastPathComponent)
            }
        }
        #expect(offenders.isEmpty, ".dsCardShadow()가 없는 카드 파일 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 셈이 카드 파일을 실제로 찾는다.
        let expected = [
            "SentenceCard.swift", "ActionCard.swift", "FeelingSummary.swift", "ActionDetailView.swift",
            "ReviewCardView.swift", "AgreementView.swift",
        ]
        for name in expected {
            #expect(cardFiles.contains(name), "\(name)을 카드 파일로 찾지 못했다: \(cardFiles)")
        }

        // 오늘의 문장 카드는 brand-tint 면이지만 카드다.
        let today = Self.withoutComments(try Self.source(named: "TodaySentenceCard.swift", in: Self.componentsFolder))
        #expect(Self.cardShadowCount(in: today) >= 1, "TodaySentenceCard.swift에 .dsCardShadow()가 없다")
    }

    @Test(
        "SEO-249 V8 Features/ 소스(주석 뺌)의 Color(.system·UIColor.system·Color(uiColor: .system·계층 스타일 .secondary/.tertiary/.quaternary·.fill.tertiary 같은 계층 채움 → 0개. 대조군: 같은 소스에서 DSColor. 를 찾음"
    )
    func featuresUseNoSystemColors() throws {
        let files = try Self.swiftFiles(in: Self.featuresFolder)
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var tokenUses = 0
        for file in files {
            let source = Self.withoutComments(try String(contentsOf: file, encoding: .utf8))
            tokenUses += Self.matches(of: #"\bDSColor\."#, in: source).count
            for line in source.components(separatedBy: .newlines) {
                for match in Self.systemColorMatches(in: line) {
                    offenders.append(
                        "\(file.lastPathComponent): \(match) | \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        #expect(offenders.isEmpty, "시스템 색 직접 사용 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 셈이 토큰 색을 읽는다.
        #expect(tokenUses >= 20, "DSColor. 사용 \(tokenUses)개")
    }

    @Test(
        "SEO-249 V9 검사 함수 → Color(.system·UIColor.system·Color(uiColor: .system·: .secondary·(.tertiary)·.fill.tertiary·List {·Form {·surface lg 배경은 잡음 / self.secondary·.dsSecondary()·DSButtonKind.secondary·주석 속 .secondary·surface md 배경은 안 잡음"
    )
    func checkerControls() {
        #expect(Self.systemColorMatches(in: ".background(Color(.systemGray5))") == ["Color(.system"])
        #expect(Self.systemColorMatches(in: "let gray = UIColor.systemGray") == ["UIColor.system"])
        #expect(
            Self.systemColorMatches(in: ".background(Color(uiColor: .systemBackground))") == [
                "Color(uiColor: .system"
            ])
        #expect(
            Self.systemColorMatches(in: ".foregroundStyle(isOverLimit ? DSColor.warning : .secondary)") == [
                ".secondary"
            ])
        #expect(Self.systemColorMatches(in: ".foregroundStyle(.tertiary)") == [".tertiary"])
        #expect(Self.systemColorMatches(in: ".foregroundStyle(.quaternary)") == [".quaternary"])
        #expect(
            Self.systemColorMatches(in: ".background(.fill.tertiary, in: .rect(cornerRadius: DSRadius.sm))") == [
                ".fill.tertiary"
            ])
        #expect(Self.listMatches(in: "        List {").count == 1)
        #expect(Self.listMatches(in: "Form {").count == 1)
        #expect(
            Self.cardSurfaceMatches(in: ".background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))").count
                == 1)
        #expect(
            Self.cardSurfaceMatches(in: ".background(parts.surface.color, in: .rect(cornerRadius: DSRadius.lg))")
                .count == 1)
        #expect(Self.cardShadowCount(in: "SentenceCard().dsCardShadow()") == 1)

        #expect(Self.systemColorMatches(in: "self.secondary = secondary").isEmpty)
        #expect(Self.systemColorMatches(in: "button.dsSecondary(onSurface: true)").isEmpty)
        #expect(Self.systemColorMatches(in: "let kind = DSButtonKind.secondary").isEmpty)
        #expect(Self.systemColorMatches(in: ".foregroundStyle(DSColor.inkSecondary)").isEmpty)
        #expect(Self.systemColorMatches(in: Self.withoutComments("Text(a)  // .secondary 대신 토큰")).isEmpty)
        #expect(Self.systemColorMatches(in: Self.withoutComments("// Color(.systemGray5)")).isEmpty)
        #expect(Self.listMatches(in: "let items: [ListItem] = []").isEmpty)
        #expect(
            Self.cardSurfaceMatches(in: ".background(DSColor.surface, in: .rect(cornerRadius: DSRadius.md))").isEmpty)
        #expect(Self.cardShadowCount(in: "SentenceCard()") == 0)
    }

    // MARK: - 검사

    /// 시스템 색을 직접 쓴 글자. 계층 스타일은 앞이 단어 글자나 `)`가 아닌 `.secondary` 등만 잡는다.
    private static func systemColorMatches(in source: String) -> [String] {
        let patterns = [
            #"\bColor\(\s*\.system"#,
            #"\bUIColor\.system"#,
            #"\bColor\(\s*uiColor:\s*\.system"#,
            #"(?<![\w)])\.(?:secondary|tertiary|quaternary|quinary)\b"#,
            #"\.fill\.(?:secondary|tertiary|quaternary|quinary)\b"#,
        ]
        return patterns.flatMap { matches(of: $0, in: source) }
    }

    /// `List {`·`Form {`(인자 있는 `List(…) {`도).
    private static func listMatches(in source: String) -> [String] {
        matches(of: #"\b(?:List|Form)\s*(?:\([^()]*\))?\s*\{"#, in: source)
    }

    /// surface를 DSRadius.lg 모서리로 깐 카드 면.
    private static func cardSurfaceMatches(in source: String) -> [String] {
        let surface = #"(?:DSColor\.surface|parts\.surface\.color)"#
        return matches(
            of: #"\.background\(\s*"# + surface + #"\s*,\s*in:\s*\.rect\(\s*cornerRadius:\s*DSRadius\.lg\s*\)"#,
            in: source)
    }

    private static func cardShadowCount(in source: String) -> Int {
        matches(of: #"\.dsCardShadow\(\s*\)"#, in: source).count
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

    /// `ios/` 아래 `folder`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func source(named name: String, in folder: String) throws -> String {
        let found = try swiftFiles(in: folder).filter { $0.lastPathComponent == name }
        try #require(found.count == 1, "\(name)을 하나만 찾아야 한다: \(found)")
        return try String(contentsOf: found[0], encoding: .utf8)
    }

    /// `//`로 시작하는 줄을 빼고, 줄 끝 `//` 주석(문자열 밖)도 잘라 낸다.
    private static func withoutComments(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .map { line -> String in
                var inString = false
                var escaped = false
                var previous: Character?
                var index = line.startIndex
                while index < line.endIndex {
                    let character = line[index]
                    if inString {
                        if escaped {
                            escaped = false
                        } else if character == "\\" {
                            escaped = true
                        } else if character == "\"" {
                            inString = false
                        }
                    } else if character == "\"" {
                        inString = true
                    } else if character == "/" && previous == "/" {
                        return String(line[..<line.index(before: index)])
                    }
                    previous = inString ? nil : character
                    index = line.index(after: index)
                }
                return line
            }
            .joined(separator: "\n")
    }

    /// 정규식이 잡은 글자들. 정규식이 틀리면 표시 글자 하나를 돌려 검사가 통과하지 않게 한다.
    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return ["<잘못된 정규식 \(pattern)>"] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
            Range(result.range, in: text).map { String(text[$0]) }
        }
    }
}
