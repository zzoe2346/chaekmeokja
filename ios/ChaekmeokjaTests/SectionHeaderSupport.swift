import Foundation
import Testing

/// 소제목을 `DSSectionHeader`로 모은 뒤(SEO-252) 화면 소스에 옛 소제목 모양이 남았는지 세는 도우미.
/// `TabSettingsButtonTests`, `LibrarySectionHeaderTests`, `SectionHeaderAdoptionTests`, `ActionListDoneHeaderTests`가 같이 쓴다.
enum SectionHeaderSource {
    static let features = "Chaekmeokja/Features/"

    /// 건드리지 않는 곳(대조군). 폴더는 `/`로 끝난다.
    /// 입력·설정 양식 머리, 그리고 소제목이 아닌 글자(찍기·동의 안내, 해보기 제안 안내 문장, 되짚어 보기 "묶기").
    /// 울림 장(`Feeling/FeelingStepView.swift`)은 SEO-275에서 칸 이름이 없어져 빠졌다(옛 소제목 모양 0개).
    static let unchanged = [
        "Settings/", "AccountDelete/", "Capture/", "Agreement/",
        "Library/BookAddView.swift", "BookDetail/BookEditSheet.swift",
        "HighlightDetail/HighlightEditSheet.swift", "MySentences/BookFilterSheet.swift",
        "ActionSuggest/ActionSuggestView.swift", "Review/ReviewView.swift",
    ]

    /// `Features/` 기준 경로의 파일(주석 뺌, 문자열은 둠).
    static func code(_ featurePath: String) throws -> String {
        DSSource.code(try MovedCopy.read(features + featurePath))
    }

    /// `Features/` 아래 모든 `.swift`의 `Features/` 기준 경로.
    static func featureFiles() throws -> [String] {
        try MovedCopy.swiftFiles(in: "Chaekmeokja/Features").map { String($0.dropFirst(features.count)) }
    }

    static func isUnchanged(_ featurePath: String) -> Bool {
        unchanged.contains { featurePath.hasPrefix($0) }
    }

    /// 옛 소제목 모양의 수.
    /// - `.dsTextStyle(.sectionTitle)` 바로 다음 줄이 `.foregroundStyle(DSColor.inkSecondary)`나 `DSColor.brand`인 글자
    /// - 글자 머리 `Section(String(…)`, `Section(model.…)`, `Section(Text(…)`, `Section("…")`
    /// - `header: { … }` 안의 `Text(`
    static func oldHeaderCount(in code: String) -> Int {
        let styled = DSSource.regexCount(
            of: #"\.dsTextStyle\(\.sectionTitle\)\s*\n\s*\.foregroundStyle\(DSColor\.(inkSecondary|brand)\)"#,
            in: code)
        let titled = DSSource.regexCount(of: #"(?<![A-Za-z0-9_])Section\((String\(|model\.|Text\(|")"#, in: code)
        let headerTexts = headerBlocks(in: code).filter { DSSource.callCount(of: "Text", in: $0) > 0 }.count
        return styled + titled + headerTexts
    }

    /// `header: {`마다 그 클로저 `{ … }`.
    static func headerBlocks(in code: String) -> [String] {
        var blocks: [String] = []
        var searchStart = code.startIndex
        while let found = code.range(of: "header: {", range: searchStart..<code.endIndex) {
            let chars = Array(code[found.upperBound...])
            let end = MovedCopy.closingIndex(["{"] + chars, from: 0)
            blocks.append("{" + String(chars[0..<max(0, end - 1)]) + "}")
            searchStart = found.upperBound
        }
        return blocks
    }

    /// `head` 뒤 첫 `{`부터 짝 `}`까지(`private var todaySection: some View` 같은 몸).
    static func body(after head: String, in code: String) throws -> String {
        try #require(MovedCopy.block(after: head, in: code), "\(head) 없음")
    }
}
