import Foundation
import Testing

/// 화면 사이 이동이 시스템 밀어 넣기(push)이고, 같은 화면 안 단계 바뀜은 `dsPhaseTransition`인지 소스(주석 뺌)로 본다
/// (SEO-209, ADR 0039). 동작(책 고르기 안 push)은 `BookPickerPushTests`가 본다.
@Suite
struct PushNavigationSourceTests {
    private static let features = "Chaekmeokja/Features/"

    /// `AppRoute`가 쌓는 상세 화면(파일, 화면 이름).
    private static let routeScreens: [(file: String, name: String)] = [
        ("HighlightDetail/HighlightDetailView.swift", "HighlightDetailView"),
        ("BookDetail/BookDetailView.swift", "BookDetailView"),
        ("Settings/SettingsView.swift", "SettingsView"),
        ("AccountDelete/DeleteReasonView.swift", "DeleteReasonView"),
    ]

    @Test(
        "SEO-209 V2 상세 5개 화면 파일에 NavigationStack 0번(부른 탭 스택에 쌓임), .navigationBarBackButtonHidden( Features 전체에서 DeleteReasonView.swift에만 1번(지우는 중 못 떠남). 대조군: 같은 셈이 BookPickerSheet.swift에서 NavigationStack 1번 이상"
    )
    func routeScreensKeepEdgeSwipe() throws {
        for screen in Self.routeScreens {
            #expect(DSSource.wordCount(of: "NavigationStack", in: try Self.code(screen.file)) == 0, "\(screen.file)")
        }

        var hidden: [String] = []
        for file in try CopySupport.swiftFiles(under: CopySupport.featuresURL) {
            let count = DSSource.count(of: ".navigationBarBackButtonHidden(", in: try Self.code(file))
            hidden += Array(repeating: file, count: count)
        }
        #expect(hidden == ["AccountDelete/DeleteReasonView.swift"], "\(hidden)")

        // 대조군: 같은 셈이 시트의 스택을 찾는다.
        let picker = try Self.code("BookPicker/BookPickerSheet.swift")
        #expect(DSSource.wordCount(of: "NavigationStack", in: picker) >= 1)
    }

    @Test(
        "SEO-209 V11 Features/ 아래 .swift(주석 뺌)에 .navigationTransition(, matchedTransitionSource, disablesAnimations, setAnimationsEnabled 0번(이동은 동작 줄이기에서도 시스템 기본). 대조군: 같은 읽기가 NavigationStack을 4번 이상 찾음"
    )
    func navigationStaysSystemDefault() throws {
        let forbidden = [
            ".navigationTransition(", "matchedTransitionSource", "disablesAnimations", "setAnimationsEnabled",
        ]
        var found: [String] = []
        var stacks = 0
        for file in try CopySupport.swiftFiles(under: CopySupport.featuresURL) {
            let code = try Self.code(file)
            for word in forbidden where code.contains(word) {
                found.append("\(file): \(word)")
            }
            stacks += DSSource.wordCount(of: "NavigationStack", in: code)
        }
        #expect(found.isEmpty, "\(found.joined(separator: "\n"))")

        // 대조군: 같은 읽기가 Features 파일을 읽어 스택을 찾는다.
        #expect(stacks >= 4)
    }

    // MARK: - 소스 읽기

    /// `Features/` 기준 경로의 소스 그대로.
    private static func source(_ file: String) throws -> String {
        try DSSource.read(features + file)
    }

    /// `Features/` 기준 경로의 소스에서 주석을 뺀 코드(문자열은 둠).
    private static func code(_ file: String) throws -> String {
        DSSource.code(try source(file))
    }
}
