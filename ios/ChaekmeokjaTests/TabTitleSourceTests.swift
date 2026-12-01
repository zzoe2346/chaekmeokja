import Foundation
import Testing

/// 세 탭(서재, 내 문장, 해보기)의 큰 제목이 `.tabTitle(_:)` 글자만 쓰고, 모든 단계에서 같은 자리에 있으며,
/// 지운 탭 제목 그림이 코드와 에셋에 남지 않는지 앱 소스(주석 줄 뺌)로 본다(SEO-227).
/// 글꼴과 움직임 없음은 `DSTabTitleTests`(DesignSystem)가 본다.
@Suite
struct TabTitleSourceTests {
    @Test(
        "SEO-227 V3 세 탭 큰 제목 → LibraryView·MySentencesView·ActionListView에 .tabTitle( 1번씩, 뒤 클로저(그림) 없음, 제목 값 \"서재\"·\"내 문장\"·\"해보기\". 대조군: 같은 읽기로 LibraryView의 .navigationTitle( 값이 \"서재\""
    )
    func threeTabsUseTextOnlyTabTitle() throws {
        let symbols = try MovedCopy.symbolValues()
        for (path, expected) in [
            (Self.libraryView, "서재"), (Self.mySentencesView, "내 문장"), (Self.actionListView, "해보기"),
        ] {
            let source = try MovedCopy.code(path)
            #expect(MovedCopy.count(of: ".tabTitle(", in: source) == 1, "\(path)")
            let call = try #require(Self.call(named: ".tabTitle(", in: source), "\(path)")
            #expect(!call.hasTrailingClosure, "\(path): \(call.text)")
            #expect(!call.text.contains("Image("), "\(path): \(call.text)")
            #expect(
                Self.titleValues(of: call.text, in: source, symbols: symbols) == [expected], "\(path): \(call.text)")
        }

        // 대조군: 같은 읽기가 접힌 작은 제목의 값을 찾는다.
        let library = try MovedCopy.code(Self.libraryView)
        let navigation = try #require(Self.call(named: ".navigationTitle(", in: library))
        #expect(Self.titleValues(of: navigation.text, in: library, symbols: symbols) == ["서재"])
    }

    @Test(
        "SEO-227 V4 로딩·실패·빈 상태 → 세 화면의 .tabTitle(이 switch model.phase 안이나 그 안에서 부르는 뷰(List, sections, list)가 아니라 단계를 담는 바깥 사슬에 걸림. 대조군: 같은 검사가 List에 건 것과 case .loaded 안에 건 것을 잡음"
    )
    func tabTitleStaysInEveryPhase() throws {
        for path in [Self.libraryView, Self.mySentencesView, Self.actionListView] {
            let source = try MovedCopy.code(path)
            #expect(MovedCopy.count(of: "switch model.phase", in: source) == 1, "\(path)")
            #expect(Self.placementProblems(in: source) == [], "\(path)")
        }

        // 대조군: 목록(불러온 뒤에만 보임)에 건 것.
        let onSections = """
                private var content: some View {
                    switch model.phase {
                    case .loading:
                        DSLoadingState()
                    case .loaded:
                        sections
                    }
                }

                private var sections: some View {
                    List {
                        Text("줄")
                    }
                    .refreshable { await load() }
                    .tabTitle(title)
                }
            """
        #expect(!Self.placementProblems(in: onSections).isEmpty)

        // 대조군: 단계 갈래 안에 건 것.
        let inCase = """
                private var content: some View {
                    switch model.phase {
                    case .loading:
                        DSLoadingState()
                    case .loaded:
                        list
                            .tabTitle(title)
                    }
                }
            """
        #expect(!Self.placementProblems(in: inCase).isEmpty)
    }

    @Test(
        "SEO-227 V6 앱과 패키지 소스(주석 줄 뺌)에 BookStackObject·HighlightPaperObject·CheckBadgeObject·.tabObject(·DSMotion.bounce·\"tab_ 그림 이름 0번, MainTabs/TabObjects.swift와 에셋 TabObjects/·tab_*.imageset 없음. 대조군: 같은 셈이 .tabTitle( 3번 이상, AppLogo.imageset 있음"
    )
    func removedPartsAreGone() throws {
        let files =
            try MovedCopy.swiftFiles(in: "Chaekmeokja")
            + MovedCopy.swiftFiles(in: "Packages").filter { $0.contains("/Sources/") && !$0.contains("/.build/") }
        #expect(files.count >= 50)

        var found: [String] = []
        var tabTitleUses = 0
        for file in files {
            let code = try MovedCopy.code(file)
            for word in Self.removedWords where code.contains(word) {
                found.append("\(file): \(word)")
            }
            tabTitleUses += MovedCopy.count(of: ".tabTitle(", in: code)
        }
        #expect(found == [], "\(found.joined(separator: "\n"))")
        #expect(!files.contains("Chaekmeokja/Features/MainTabs/TabObjects.swift"))

        let manager = FileManager.default
        let assets = MovedCopy.iosRoot.appendingPathComponent("Chaekmeokja/Resources/Assets.xcassets")
        #expect(!manager.fileExists(atPath: assets.appendingPathComponent("TabObjects").path))
        let walker = try #require(manager.enumerator(atPath: assets.path))
        let tabImages = walker.compactMap { $0 as? String }.filter {
            ($0 as NSString).lastPathComponent.hasPrefix("tab_") && $0.hasSuffix(".imageset")
        }
        #expect(tabImages == [], "\(tabImages)")

        // 대조군: 같은 읽기가 새 제목과 남는 에셋을 찾는다.
        #expect(tabTitleUses >= 3)
        #expect(manager.fileExists(atPath: assets.appendingPathComponent("AppLogo.imageset").path))
        #expect(Self.removedWords.filter { "        BookStackObject()".contains($0) } == ["BookStackObject"])
    }

    // MARK: - 소스 읽기

    private static let libraryView = "Chaekmeokja/Features/Library/LibraryView.swift"
    private static let mySentencesView = "Chaekmeokja/Features/MySentences/MySentencesView.swift"
    private static let actionListView = "Chaekmeokja/Features/Actions/ActionListView.swift"

    /// 지운 탭 제목 그림, 그 수식어, 튀는 토큰, 그림 에셋 이름.
    private static let removedWords = [
        "BookStackObject", "HighlightPaperObject", "CheckBadgeObject", ".tabObject(", "DSMotion.bounce",
        "\"tab_book_", "\"tab_paper_", "\"tab_marker\"", "\"tab_badge\"", "\"tab_checkmark\"",
    ]

    /// `name`(예: `.tabTitle(`)으로 시작하는 첫 호출의 괄호까지 글과, 그 뒤에 뒤 클로저(`{`)가 붙는지.
    private static func call(named name: String, in source: String) -> (text: String, hasTrailingClosure: Bool)? {
        guard let range = source.range(of: name) else { return nil }
        let chars = Array(source[range.lowerBound...])
        let open = name.count - 1
        let close = MovedCopy.closingIndex(chars, from: open)
        var next = close + 1
        while next < chars.count, chars[next] == " " { next += 1 }
        let trailing = next < chars.count && chars[next] == "{"
        return (String(chars[0...close]), trailing)
    }

    /// 제목 호출에 쓰인 카탈로그 값. 첫 인자가 `title` 하나면 init 기본값(`title: String = String(localized: .키)`)의 값.
    private static func titleValues(of call: String, in source: String, symbols: [String: [String]]) -> [String] {
        let values = MovedCopy.usedValues(in: call, symbols: symbols)
        guard values.isEmpty, call.contains("(title") else { return values }
        guard
            let range = source.range(of: "title: String = String\\(localized: \\.\\w+\\)", options: .regularExpression)
        else { return [] }
        return MovedCopy.usedValues(in: String(source[range]), symbols: symbols)
    }

    /// `.tabTitle(`이 모든 단계에서 보이는 자리가 아닌 까닭들. 비면 바깥 사슬에 걸렸다.
    private static func placementProblems(in source: String) -> [String] {
        let lines = source.components(separatedBy: "\n")
        guard let line = lines.firstIndex(where: { $0.contains(".tabTitle(") }) else { return [".tabTitle( 없음"] }
        guard let phaseSwitch = MovedCopy.block(after: "switch model.phase", in: source) else {
            return ["switch model.phase 없음"]
        }
        var problems: [String] = []

        let heads = MovedCopy.enclosingHeads(ofLineAt: line, in: lines)
        if let branch = heads.first(where: MovedCopy.isBranchHead) {
            problems.append("갈래 안: \(branch)")
        }
        if let declaration = heads.first(where: { $0.contains("some View {") }),
            let name = declarationName(declaration), references(name, in: phaseSwitch)
        {
            problems.append("단계 갈래에서 부르는 뷰 안: \(name)")
        }

        if let head = chainHead(ofLineAt: line, in: lines) {
            if head.hasPrefix("List") { problems.append("목록에 걸림: \(head)") }
            if isIdentifier(head), references(head, in: phaseSwitch) {
                problems.append("단계 갈래에서 부르는 뷰에 걸림: \(head)")
            }
        } else {
            problems.append("사슬 머리 없음")
        }
        return problems
    }

    /// 그 줄이 붙은 수식어 사슬의 머리 줄(앞뒤 공백 뺌). 같은 들여쓰기에서 위로 올라가며 `.`과 `}`로 시작하지 않는 첫 줄.
    private static func chainHead(ofLineAt modifierLine: Int, in lines: [String]) -> String? {
        let indent = indentation(of: lines[modifierLine])
        var index = modifierLine - 1
        while index >= 0 {
            let line = lines[index]
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            index -= 1
            if trimmed.isEmpty { continue }
            let lineIndent = indentation(of: line)
            if lineIndent > indent { continue }
            if lineIndent < indent { return trimmed }
            if trimmed.hasPrefix(".") || trimmed.hasPrefix("}") || trimmed.hasPrefix("#") { continue }
            return trimmed
        }
        return nil
    }

    /// `private var list: some View {` → `list`, `private func screen(…` → `screen`.
    private static func declarationName(_ line: String) -> String? {
        guard let range = line.range(of: "(var|func) \\w+", options: .regularExpression) else { return nil }
        return String(line[range].split(separator: " ").last ?? "")
    }

    private static func isIdentifier(_ text: String) -> Bool {
        !text.isEmpty && text.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" }
    }

    /// `text`에 `name`이 낱말로 쓰였는지.
    private static func references(_ name: String, in text: String) -> Bool {
        text.range(of: "\\b\(name)\\b", options: .regularExpression) != nil
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }
}
