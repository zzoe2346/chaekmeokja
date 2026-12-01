import DesignSystem
import Foundation
import SwiftUI
import Testing

/// 탭 큰 제목(`.tabTitle(_:)`, `Components/DSTabTitle.swift`)이 본명조 글자만 그리고 움직이지 않는지(SEO-227).
/// 글꼴과 갤러리는 값으로, 그림·움직임이 없는 것은 소스(주석 줄 뺌)로 보고 옛 탭 제목 그림 모양을 대조군으로 둔다.
@MainActor
@Suite
struct DSTabTitleTests {
    @Test(
        "SEO-227 V1 DSTextStyle.brandTitle.font → DSFont.serif(.semibold, size: 34, relativeTo: .largeTitle)와 같음. 대조군: .largeTitle.bold(), serif(.regular, 34), serif(.semibold, 28)과는 다름"
    )
    func brandTitleIsSerifSemibold34() {
        let expected = DSFont.serif(.semibold, size: 34, relativeTo: .largeTitle)
        #expect(DSTextStyle.brandTitle.font == expected)

        // 대조군: 같은 비교가 시스템 큰 제목, 다른 굵기, 다른 크기를 가른다.
        #expect(expected != Font.largeTitle.bold())
        #expect(expected != DSFont.serif(.regular, size: 34, relativeTo: .largeTitle))
        #expect(expected != DSFont.serif(.semibold, size: 28, relativeTo: .largeTitle))
    }

    @Test(
        "SEO-227 V2 DSTabTitle.swift(주석 줄 뺌) → ToolbarItem(placement: .topBarLeading) 1번, .dsTextStyle(.tabTitle) 1번 이상, 다른 역할 0번, .frame(maxWidth: .infinity, alignment: .leading) 1번 이상, Image(·systemImage·.font( 0번. 대조군: 같은 셈이 옛 제목 그림 모양에서 그림과 글꼴을 찾음"
    )
    func tabTitleDrawsSerifTextOnly() throws {
        let source = try Self.code(Self.tabTitleFile)

        #expect(Self.count(of: "ToolbarItem(placement: .topBarLeading)", in: source) == 1)
        #expect(Self.count(of: ".dsTextStyle(.tabTitle)", in: source) >= 1)
        #expect(Self.count(of: ".dsTextStyle(.", in: source) == Self.count(of: ".dsTextStyle(.tabTitle)", in: source))
        #expect(Self.count(of: ".frame(maxWidth: .infinity, alignment: .leading)", in: source) >= 1)
        #expect(Self.found(Self.pictureWords, in: source) == [])

        // 대조군: 같은 셈이 제목 앞에 그림을 두고 시스템 큰 제목 글꼴을 쓰던 옛 모양을 잡는다.
        #expect(Self.count(of: "ToolbarItem(placement: .largeTitle)", in: Self.oldShape) == 1)
        #expect(Self.found(Self.pictureWords, in: Self.oldShape) == ["Image(", ".font("])
    }

    @Test(
        "SEO-227 V5 탭에 들어올 때 → DSTabTitle.swift(주석 줄 뺌)에 .onAppear·.task·.id(·DSMotion·.transition(·.dsAnimation(·.symbolEffect(·.scaleEffect(·.offset(·withAnimation(·.animation( 같은 움직임 글자 0번. 대조군: 같은 셈이 옛 제목 그림 모양의 .id(·.onAppear를 찾음"
    )
    func tabTitleDoesNotMoveOnEnter() throws {
        let source = try Self.code(Self.tabTitleFile)
        #expect(Self.count(of: "ToolbarItem(placement: .topBarLeading)", in: source) == 1)
        #expect(Self.found(Self.motionWords, in: source) == [])

        // 대조군: 탭에 들어올 때마다 그림을 새로 만들어 움직임을 다시 틀던 옛 모양을 잡는다.
        #expect(Self.found(Self.motionWords, in: Self.oldShape) == [".onAppear", ".id("])
    }

    @Test(
        "SEO-227 V7 DSMotion.swift(주석 줄 뺌)의 enum DSMotion에 static var/let/func bounce 정의 0번, DesignSystem 소스에 DSMotion.bounce 0번. 대조군: 같은 셈이 press, standard, gentle, fade 정의를 1번씩 찾음"
    )
    func motionHasNoBounceToken() throws {
        let file = try Self.code(Self.sourcesRoot.appendingPathComponent("Components/DSMotion.swift"))
        let motion = try #require(Self.body(of: "enum DSMotion", in: file))
        #expect(Self.definitions(of: "bounce", in: motion) == 0)
        for token in ["press", "standard", "gentle", "fade"] {
            #expect(Self.definitions(of: token, in: motion) == 1, "\(token)")
        }

        let files = try Self.designSystemFiles()
        #expect(files.count >= 10)
        var uses: [String] = []
        var pressUses = 0
        for file in files {
            let code = try Self.code(file)
            if code.contains("DSMotion.bounce") { uses.append(file.lastPathComponent) }
            pressUses += Self.count(of: "DSMotion.press", in: code)
        }
        #expect(uses == [])
        // 대조군: 같은 읽기로 남는 토큰을 쓰는 곳은 찾는다.
        #expect(pressUses >= 1)
    }

    @Test(
        "SEO-227 V8 컴포넌트 보기 → component \".tabTitle\", file \"DSTabTitle\", 칸 1개 이상인 묶음 1개. 묶음·칸 이름에 BookStack, HighlightPaper, CheckBadge, TabObject, bounce 0번. 대조군: DSMotion 묶음은 칸이 있고, 같은 거름이 BookStackObject를 잡음"
    )
    func galleryShowsTabTitleWithoutRemovedParts() throws {
        let sections = ComponentGallery.sections
        let tabTitle = sections.filter { $0.component == ".tabTitle" }
        #expect(tabTitle.count == 1)
        let section = try #require(tabTitle.first)
        #expect(section.file == "DSTabTitle")
        #expect(section.cells.count >= 1)

        let names = sections.flatMap { [$0.component, $0.file] + $0.cells.map(\.title) }
        #expect(Self.removedNames(in: names) == [])

        // 대조군: 갤러리 묶음을 읽고 있고, 같은 거름이 지운 부품 이름을 잡는다.
        let motion = try #require(sections.first { $0.component == "DSMotion" })
        #expect(!motion.cells.isEmpty)
        #expect(Self.removedNames(in: ["DSMotion", "BookStackObject", "누름 반응 카드"]) == ["BookStackObject"])
    }

    @Test(
        "SEO-227 V9 (더함) 큰 제목 글자 → DSTabTitle.swift(주석 줄 뺌)에 .accessibilityAddTraits(.isHeader) 1번 이상(VoiceOver가 제목으로 읽음). 대조군: 같은 셈이 옛 제목 그림 모양에서 1번 찾음"
    )
    func tabTitleIsHeader() throws {
        let source = try Self.code(Self.tabTitleFile)
        #expect(Self.count(of: ".accessibilityAddTraits(.isHeader)", in: source) >= 1)

        #expect(Self.count(of: ".accessibilityAddTraits(.isHeader)", in: Self.oldShape) == 1)
    }

    // MARK: - 소스 읽기

    /// 제목 앞 그림이나 글꼴 직접 지정.
    private static let pictureWords = ["Image(", "systemImage", ".font("]

    /// 탭에 들어올 때 움직임을 만드는 글자.
    private static let motionWords = [
        ".onAppear", ".task", ".id(", "DSMotion", ".transition(", ".dsAnimation(", ".dsPhaseTransition(",
        ".symbolEffect(", ".scaleEffect(", ".offset(", ".rotationEffect(", "withAnimation(", ".animation(",
        ".contentTransition(", "phaseAnimator", "keyframeAnimator",
    ]

    /// 지운 탭 제목 그림과 튀는 토큰의 이름 조각.
    private static let removedWords = ["BookStack", "HighlightPaper", "CheckBadge", "TabObject", "bounce"]

    /// 옛 탭 제목 그림(SEO-211 `TabObjects.swift`)의 모양. 대조군으로만 쓴다.
    private static let oldShape = """
        ToolbarItem(placement: .largeTitle) {
            HStack(spacing: DSSpacing.s2) {
                Image("tab_badge")
                    .id(visit)
                Text(title)
                    .font(.largeTitle.bold())
                    .accessibilityAddTraits(.isHeader)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onAppear { visit += 1 }
        """

    private static var sourcesRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
            .appendingPathComponent("Sources/DesignSystem", isDirectory: true)
    }

    private static var tabTitleFile: URL {
        sourcesRoot.appendingPathComponent("Components/DSTabTitle.swift")
    }

    /// `Sources/DesignSystem/` 아래 모든 `.swift`.
    private static func designSystemFiles() throws -> [URL] {
        let enumerator = try #require(FileManager.default.enumerator(at: sourcesRoot, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀 글.
    private static func code(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
            .components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// `words` 중 `text`에 든 것(목록 순서).
    private static func found(_ words: [String], in text: String) -> [String] {
        words.filter { text.contains($0) }
    }

    /// `static var|let|func <name>` 정의 수.
    private static func definitions(of name: String, in text: String) -> Int {
        let pattern = "static\\s+(var|let|func)\\s+\(name)\\b"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// `head` 뒤 첫 `{`부터 짝 `}`까지. 없으면 nil.
    private static func body(of head: String, in text: String) -> String? {
        guard let start = text.range(of: head) else { return nil }
        var depth = 0
        var opened: String.Index?
        var index = start.upperBound
        while index < text.endIndex {
            let char = text[index]
            if char == "{" {
                if opened == nil { opened = index }
                depth += 1
            } else if char == "}", opened != nil {
                depth -= 1
                if depth == 0, let opened { return String(text[opened...index]) }
            }
            index = text.index(after: index)
        }
        return nil
    }

    /// 지운 부품 이름 조각이 든 이름.
    private static func removedNames(in names: [String]) -> [String] {
        names.filter { name in removedWords.contains { name.localizedCaseInsensitiveContains($0) } }
    }
}
