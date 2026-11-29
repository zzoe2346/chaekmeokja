import DesignSystem
import Foundation
import Testing

/// 독서 흐름 화면(독서 중, 되짚어 보기, 해보기 제안, 요약, 알림 묻기, 책 고르기, 책 추가, 촬영 원본 보기)이
/// 아래 버튼 자리, 단계 표시, 묻는 시트, 접고 펴는 머리, 에러 문구, 글자를 공용 부품으로 그리는지 소스(주석 뺌)로 본다(SEO-204).
@MainActor
@Suite
struct ReadingFlowComponentsSourceTests {
    /// 아래 버튼 자리를 시스템 수정자로 직접 그리는 글. `DSBottomBar` 안에서만 쓴다.
    static let bottomSafeAreaBar = #"safeAreaBar\(\s*edge:\s*\.bottom"#
    static let bottomSafeAreaInset = #"safeAreaInset\(\s*edge:\s*\.bottom"#

    @Test(
        "SEO-204 V1 독서 흐름 화면의 아래 버튼 자리 → Reading·ActionSuggest·Summary·BookAdd·Capture에 DSBottomBar 1번 이상, ReviewView 2번 이상, NotifyAskSheet 포함 7곳에 bottom safeAreaBar·safeAreaInset 0번. 대조군: DSBottomBar.swift에 safeAreaBar(edge: .bottom)"
    )
    func bottomBarsUseDSBottomBar() throws {
        let atLeastOne = [
            "ReadingView.swift", "ActionSuggestView.swift", "SummaryView.swift", "BookAddView.swift",
            "CaptureView.swift",
        ]
        for name in atLeastOne {
            let source = try #require(try DSSource.feature(named: name), "\(name)를 하나만 찾아야 한다")
            #expect(Self.bottomBarCount(in: source) >= 1, "\(name)의 DSBottomBar")
        }
        let review = try #require(try DSSource.feature(named: "ReviewView.swift"), "ReviewView.swift를 하나만 찾아야 한다")
        #expect(Self.bottomBarCount(in: review) >= 2, "ReviewView의 바와 원본 보기 쪽수 바")

        for name in atLeastOne + ["ReviewView.swift", "NotifyAskSheet.swift"] {
            let source = try #require(try DSSource.feature(named: name), "\(name)를 하나만 찾아야 한다")
            #expect(
                DSSource.regexCount(of: Self.bottomSafeAreaBar, in: source) == 0, "\(name)의 safeAreaBar(edge: .bottom)")
            #expect(
                DSSource.regexCount(of: Self.bottomSafeAreaInset, in: source) == 0,
                "\(name)의 safeAreaInset(edge: .bottom)")
        }

        // 대조군: 같은 셈이 공용 부품 안의 아래 바는 찾는다.
        let bar = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Components/DSBottomBar.swift"))
        #expect(DSSource.regexCount(of: Self.bottomSafeAreaBar, in: bar) >= 1)
    }

    @Test(
        "SEO-204 V2 되짚어 보기 단계 표시 → ReviewView에 DSStepIndicator( 1번, .navigationSubtitle( 0번. 대조군: DSStepIndicator(current: 1, total: 3)의 읽는 글 \"2 / 3\", 점은 지남·지금·남음"
    )
    func reviewUsesStepIndicator() throws {
        let review = try #require(try DSSource.feature(named: "ReviewView.swift"), "ReviewView.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "DSStepIndicator", in: review) == 1)
        #expect(DSSource.count(of: ".navigationSubtitle(", in: review) == 0)

        // 대조군: 그 부품은 되짚어 보기의 "1 / 3" 꼴로 읽는다.
        let step = DSStepIndicator(current: 1, total: 3)
        #expect(step.spokenText == "2 / 3")
        #expect(step.dots == [.done, .current, .upcoming])
    }

    @Test(
        "SEO-204 V3 알림 묻기 시트 → NotifyAskSheet에 DSPromptSheet( 1번, ScrollView 0번, DSIconTile( 1번 이상, .presentationDetents( 1번 이상. 대조군: DSPromptSheet.swift에 ScrollView와 .dsBottomBar 1번 이상"
    )
    func notifyAskUsesPromptSheet() throws {
        let sheet = try #require(
            try DSSource.feature(named: "NotifyAskSheet.swift"), "NotifyAskSheet.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "DSPromptSheet", in: sheet) == 1)
        #expect(DSSource.wordCount(of: "ScrollView", in: sheet) == 0)
        #expect(DSSource.callCount(of: "DSIconTile", in: sheet) >= 1)
        #expect(DSSource.count(of: ".presentationDetents(", in: sheet) >= 1)

        // 대조군: 스크롤과 아래 바는 틀이 그린다.
        let frame = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Components/DSPromptSheet.swift"))
        #expect(DSSource.wordCount(of: "ScrollView", in: frame) >= 1)
        #expect(DSSource.regexCount(of: #"\.dsBottomBar\b"#, in: frame) >= 1)
    }

    @Test(
        "SEO-204 V4 책 고르기·책 추가 → BookPickerSheet에 DSDisclosureRow( 1번, \"chevron.up\"·\"chevron.down\" 0번, BookAddView에 DSInlineError( 1번. 대조군: DSDisclosureRow isExpanded true → .expanded, false → .collapsed"
    )
    func bookPickerAndAddUseSharedParts() throws {
        let picker = try #require(
            try DSSource.feature(named: "BookPickerSheet.swift"), "BookPickerSheet.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "DSDisclosureRow", in: picker) == 1)
        #expect(DSSource.count(of: "\"chevron.up\"", in: picker) == 0)
        #expect(DSSource.count(of: "\"chevron.down\"", in: picker) == 0)

        let add = try #require(try DSSource.feature(named: "BookAddView.swift"), "BookAddView.swift를 하나만 찾아야 한다")
        #expect(DSSource.callCount(of: "DSInlineError", in: add) == 1)

        // 대조군: 꺾쇠 방향은 부품이 펼침 상태로 고른다.
        #expect(DSDisclosureRow("다 읽은 책", isExpanded: true) {}.direction == .expanded)
        #expect(DSDisclosureRow("다 읽은 책", isExpanded: false) {}.direction == .collapsed)
    }

    @Test(
        "SEO-204 V5 Reading·Summary·ActionSuggest·BookPicker·Capture·Review·Session 폴더와 BookAddView의 .swift(주석 뺌) → .font(. 0번, .system(size: 0번, ReadingView에 .dsTextStyle(.number) 1번 이상, timerSize 0번. 대조군: 읽은 파일 15개 이상, DSTextStyle.swift에서 .font(.를 찾음"
    )
    func readingFlowUsesTextStyles() throws {
        let features = CopySupport.featuresURL
        let folders = ["Reading/", "Summary/", "ActionSuggest/", "BookPicker/", "Capture/", "Review/", "Session/"]
        let files = try CopySupport.swiftFiles(under: features).filter { path in
            path == "Library/BookAddView.swift" || folders.contains { path.hasPrefix($0) }
        }
        #expect(files.count >= 15, "맡은 파일을 읽지 못했다: \(files)")
        #expect(files.contains("Library/BookAddView.swift"), "읽은 파일: \(files)")
        #expect(files.contains("Session/SessionFlowView.swift"), "읽은 파일: \(files)")

        var violations: [String] = []
        for path in files {
            let source = DSSource.code(
                try String(contentsOf: features.appendingPathComponent(path), encoding: .utf8))
            if DSSource.count(of: ".font(.", in: source) > 0 { violations.append("\(path): .font(.") }
            if DSSource.count(of: ".system(size:", in: source) > 0 { violations.append("\(path): .system(size:") }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        let reading = try #require(try DSSource.feature(named: "ReadingView.swift"), "ReadingView.swift를 하나만 찾아야 한다")
        #expect(DSSource.count(of: ".dsTextStyle(.number)", in: reading) >= 1)
        #expect(DSSource.wordCount(of: "timerSize", in: reading) == 0)

        // 대조군: 같은 셈이 글자 역할을 정의하는 곳에서는 글꼴 지정을 찾는다.
        let textStyle = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Tokens/DSTextStyle.swift"))
        #expect(DSSource.count(of: ".font(.", in: textStyle) >= 1)
    }

    // MARK: - 세기

    /// 아래 버튼 자리 부품을 쓴 수(`.dsBottomBar` 수정자와 `DSBottomBar(` 직접 부르기).
    private static func bottomBarCount(in source: String) -> Int {
        DSSource.regexCount(of: #"\.dsBottomBar\b"#, in: source) + DSSource.callCount(of: "DSBottomBar", in: source)
    }
}
