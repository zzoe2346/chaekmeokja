import Foundation
import Testing

/// QA10(2026-11-13 시뮬레이터 둘째)에서 고친 모양을 소스로 본다.
@Suite
struct QA10SourceTests {
    @Test(
        "IOS-28 QA10-01 탭 스택에 푸시하는 화면(AppRouteDestination) 다섯 곳 작은 제목 → HighlightDetailView, ActionDetailView, BookDetailView, SettingsView, DeleteReasonView에 .navigationBarTitleDisplayMode(.inline) 1번씩. 대조군: LibraryView에 0번"
    )
    func pushedRouteScreensUseInlineTitle() throws {
        let inline = ".navigationBarTitleDisplayMode(.inline)"
        let pushed = [
            "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift",
            "Chaekmeokja/Features/ActionDetail/ActionDetailView.swift",
            "Chaekmeokja/Features/BookDetail/BookDetailView.swift",
            "Chaekmeokja/Features/Settings/SettingsView.swift",
            "Chaekmeokja/Features/AccountDelete/DeleteReasonView.swift",
        ]
        for path in pushed {
            #expect(Self.count(of: inline, in: try Self.source(at: path)) == 1, "\(path)")
        }

        // 대조군: 탭 첫 화면인 서재는 큰 제목(맞춤 큰 제목 자리)을 쓴다.
        let library = try Self.source(at: "Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(Self.count(of: inline, in: library) == 0)
    }

    @Test(
        "ACT-01 QA10-02 해보기 제안 묶음 폭 고정 → ActionSuggestView.swift에서 ScrollView 안 묶음(content를 담은 VStack) 바로 뒤에 .frame(maxWidth: .infinity, alignment: .leading) 1번. 대조군: .animation(.smooth, value: model.phase) 1번"
    )
    func actionSuggestWidthIsFixed() throws {
        // 줄 앞뒤 공백을 지워 들여쓰기와 상관없이 세 줄이 이어지는지 본다.
        let lines = try Self.source(at: "Chaekmeokja/Features/ActionSuggest/ActionSuggestView.swift")
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .joined(separator: "\n")
        #expect(Self.count(of: "content\n}\n.frame(maxWidth: .infinity, alignment: .leading)", in: lines) == 1)

        // 대조군: 같은 셈이 단계 애니메이션 줄을 찾는다.
        #expect(Self.count(of: ".animation(.smooth, value: model.phase)", in: lines) == 1)
    }

    @Test(
        "ACT-02 QA10-03 해보기 제안 아래 버튼 묶음 → ActionSuggestView.swift에 .safeAreaBar(edge: .bottom) 1번. 대조군: ActionDetailView.swift에 .safeAreaBar(edge: .bottom) 1번"
    )
    func actionSuggestButtonsUseSafeAreaBar() throws {
        let suggest = try Self.source(at: "Chaekmeokja/Features/ActionSuggest/ActionSuggestView.swift")
        #expect(Self.count(of: ".safeAreaBar(edge: .bottom)", in: suggest) == 1)

        // 대조군: 같은 셈이 해보기 상세의 버튼 묶음을 찾는다.
        let detail = try Self.source(at: "Chaekmeokja/Features/ActionDetail/ActionDetailView.swift")
        #expect(Self.count(of: ".safeAreaBar(edge: .bottom)", in: detail) == 1)
    }

    @Test(
        "IOS-28 QA10-06 QA10-07 책 상세와 문장 상세 위 막대 제목 → BookDetailView.swift에 .navigationTitle(model?.title ?? \"\") 1번, HighlightDetailView.swift에 .navigationTitle(\"문장\") 1번. 대조군: SettingsView.swift에 .navigationTitle(\"설정\") 1번"
    )
    func detailScreensHaveBarTitle() throws {
        let book = try Self.source(at: "Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        #expect(Self.count(of: ".navigationTitle(model?.title ?? \"\")", in: book) == 1)

        let highlight = try Self.source(at: "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift")
        #expect(Self.count(of: ".navigationTitle(\"문장\")", in: highlight) == 1)

        // 대조군: 같은 셈이 설정의 제목을 찾는다.
        let settings = try Self.source(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(Self.count(of: ".navigationTitle(\"설정\")", in: settings) == 1)
    }

    @Test(
        "SET-01 QA10-08 토글은 강조색 → SettingsView.swift, AgreementView.swift에 .tint(DSColor.brand) 1번씩. 대조군: LibraryView.swift에 0번"
    )
    func togglesUseBrandTint() throws {
        let tint = ".tint(DSColor.brand)"
        let settings = try Self.source(at: "Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(Self.count(of: tint, in: settings) == 1)

        // 동의 화면은 2026-11-13-user-ai-consent에서 토글 대신 체크 버튼이 된다. 토글이 남아 있으면 강조색 1번.
        let agreement = try Self.source(at: "Chaekmeokja/Features/Agreement/AgreementView.swift")
        #expect(Self.count(of: "Toggle(", in: agreement) == 0 || Self.count(of: tint, in: agreement) == 1)

        // 대조군: 토글이 없는 서재에는 없다.
        let library = try Self.source(at: "Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(Self.count(of: tint, in: library) == 0)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 파일 하나를 읽고 주석 줄을 뺀다.
    private static func source(at path: String) throws -> String {
        let text = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
