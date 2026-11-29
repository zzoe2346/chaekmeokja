import Foundation
import Testing

/// 화면이 글꼴을 직접 지정하지 않고 디자인 시스템의 글자 역할(`DSTextStyle`)만 쓰는지 소스(주석 줄 뺌)로 본다(SEO-202).
/// 아직 옮기지 않은 파일은 `pending`에 둔다. 옮기면 목록에서 빼고, 목록은 줄기만 한다.
@Suite
struct FontSourceTests {
    /// 직접 쓰면 안 되는 글자.
    static let forbidden = ".font(."

    /// 아직 `DSTextStyle`로 옮기지 않은 화면. SEO-203, SEO-204, SEO-205가 옮기며 뺀다.
    static let pending: Set<String> = [
        "AccountDelete/DeleteReasonView.swift",
        "ActionDetail/ActionDetailView.swift",
        "ActionSuggest/ActionSuggestView.swift",
        "Actions/ActionListView.swift",
        "Agreement/AgreementView.swift",
        "BookDetail/BookDetailView.swift",
        "BookPicker/BookPickerSheet.swift",
        "Capture/CameraNotice.swift",
        "Capture/CaptureView.swift",
        "Guide/GuideSheet.swift",
        "HighlightDetail/EditFieldFooter.swift",
        "HighlightDetail/HighlightDetailView.swift",
        "Launch/UpdateRequiredView.swift",
        "Library/BookAddView.swift",
        "Library/LibraryView.swift",
        "MainTabs/TabObjects.swift",
        "MySentences/MySentencesView.swift",
        "Reading/ReadingView.swift",
        "Review/ReviewView.swift",
        "ReviewCard/ReviewCardView.swift",
        "Settings/OpenSourceLicensesView.swift",
        "Settings/SettingsView.swift",
        "SignIn/SignInView.swift",
        "Summary/NotifyAskSheet.swift",
        "Summary/SummaryView.swift",
    ]

    /// SEO-202 때 글꼴을 직접 쓰던 파일 25개. `pending`은 이 안에서 줄기만 한다. 이 목록은 늘리지 않는다.
    static let baseline: Set<String> = [
        "AccountDelete/DeleteReasonView.swift",
        "ActionDetail/ActionDetailView.swift",
        "ActionSuggest/ActionSuggestView.swift",
        "Actions/ActionListView.swift",
        "Agreement/AgreementView.swift",
        "BookDetail/BookDetailView.swift",
        "BookPicker/BookPickerSheet.swift",
        "Capture/CameraNotice.swift",
        "Capture/CaptureView.swift",
        "Guide/GuideSheet.swift",
        "HighlightDetail/EditFieldFooter.swift",
        "HighlightDetail/HighlightDetailView.swift",
        "Launch/UpdateRequiredView.swift",
        "Library/BookAddView.swift",
        "Library/LibraryView.swift",
        "MainTabs/TabObjects.swift",
        "MySentences/MySentencesView.swift",
        "Reading/ReadingView.swift",
        "Review/ReviewView.swift",
        "ReviewCard/ReviewCardView.swift",
        "Settings/OpenSourceLicensesView.swift",
        "Settings/SettingsView.swift",
        "SignIn/SignInView.swift",
        "Summary/NotifyAskSheet.swift",
        "Summary/SummaryView.swift",
    ]

    @Test(
        "SEO-202 V17 Features/ 아래 .swift(주석 줄 뺌, pending 빼고)에 .font(. 0번. 대조군: 같은 셈이 DSTextStyle.swift에서는 .font(.를 1번 이상 찾음"
    )
    func featuresUseTextStylesOnly() throws {
        var violations: [String] = []
        for file in try Self.featureFiles() where !Self.pending.contains(file) {
            for (number, line) in try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            where line.contains(Self.forbidden) {
                violations.append("\(file):\(number) \(line.trimmingCharacters(in: .whitespaces))")
            }
        }
        #expect(violations.isEmpty, "\(violations.joined(separator: "\n"))")

        // 대조군: 같은 읽기로 글자 역할을 정의하는 곳에서는 글꼴 지정이 보인다.
        let textStyle = try Self.codeLines(at: Self.textStyleFile)
        #expect(textStyle.filter { $0.text.contains(Self.forbidden) }.count >= 1)
    }

    @Test(
        "SEO-202 V18 pending의 파일은 모두 있고 .font(.를 1번 이상 씀(다 옮겼으면 목록에서 뺀다). 대조군: pending 밖 LaunchFailedView.swift는 같은 셈으로 0번, DSTextStyle.swift는 1번 이상"
    )
    func pendingListOnlyShrinks() throws {
        let files = try Self.featureFiles()
        for file in Self.pending.sorted() {
            #expect(files.contains(file), "\(file)")
            let lines = try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(file))
            #expect(lines.contains { $0.text.contains(Self.forbidden) }, "\(file)")
        }

        let outside = "Launch/LaunchFailedView.swift"
        #expect(!Self.pending.contains(outside))
        let launch = try Self.codeLines(at: Self.featuresRoot.appendingPathComponent(outside))
        #expect(!launch.contains { $0.text.contains(Self.forbidden) })

        let textStyle = try Self.codeLines(at: Self.textStyleFile)
        #expect(textStyle.contains { $0.text.contains(Self.forbidden) })
    }

    @Test(
        "SEO-202 V19 pending은 SEO-202 때의 25개 목록 안에만 있고 25개 이하(새 파일을 넣지 않음). 대조군: 같은 검사가 목록에 없는 Library/NewView.swift를 넣으면 그 파일을 잡음"
    )
    func pendingHoldsNoNewFiles() {
        #expect(Self.baseline.count == 25)
        #expect(Self.pending.count <= 25)
        #expect(Self.notInBaseline(Self.pending).isEmpty, "\(Self.notInBaseline(Self.pending))")

        #expect(Self.notInBaseline(Self.pending.union(["Library/NewView.swift"])) == ["Library/NewView.swift"])
    }

    // MARK: - 소스 읽기

    private static func notInBaseline(_ files: Set<String>) -> [String] {
        files.subtracting(baseline).sorted()
    }

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static var featuresRoot: URL {
        iosRoot.appendingPathComponent("Chaekmeokja/Features")
    }

    private static var textStyleFile: URL {
        iosRoot.appendingPathComponent("Packages/DesignSystem/Sources/DesignSystem/Tokens/DSTextStyle.swift")
    }

    /// `Features/`에서 본 상대 경로 목록.
    private static func featureFiles() throws -> [String] {
        let root = featuresRoot.standardizedFileURL.path
        guard let walker = FileManager.default.enumerator(atPath: root) else { return [] }
        return walker.compactMap { $0 as? String }.filter { $0.hasSuffix(".swift") }.sorted()
    }

    /// 주석 줄을 뺀 (줄 번호, 글) 목록.
    private static func codeLines(at url: URL) throws -> [(number: Int, text: String)] {
        let text = try String(contentsOf: url, encoding: .utf8)
        return text.components(separatedBy: .newlines).enumerated()
            .filter { !$0.element.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .map { (number: $0.offset + 1, text: $0.element) }
    }
}
