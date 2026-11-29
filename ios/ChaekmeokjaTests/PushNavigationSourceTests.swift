import Foundation
import Testing

/// 화면 사이 이동이 시스템 밀어 넣기(push)이고, 같은 화면 안 단계 바뀜은 `dsPhaseTransition`인지 소스(주석 뺌)로 본다
/// (SEO-209, ADR 0039). 동작(책 고르기 안 push)은 `BookPickerPushTests`가 본다.
@Suite
struct PushNavigationSourceTests {
    private static let features = "Chaekmeokja/Features/"

    /// 탭 스택(서재·해보기·문장)과 복습 카드 시트의 스택.
    private static let tabStacks = [
        "Library/LibraryView.swift",
        "Actions/ActionListView.swift",
        "MySentences/MySentencesView.swift",
        "ReviewCard/ReviewCardView.swift",
    ]

    /// `AppRoute`가 쌓는 상세 화면(파일, 화면 이름).
    private static let routeScreens: [(file: String, name: String)] = [
        ("HighlightDetail/HighlightDetailView.swift", "HighlightDetailView"),
        ("ActionDetail/ActionDetailView.swift", "ActionDetailView"),
        ("BookDetail/BookDetailView.swift", "BookDetailView"),
        ("Settings/SettingsView.swift", "SettingsView"),
        ("AccountDelete/DeleteReasonView.swift", "DeleteReasonView"),
    ]

    private static let routeDestination = "MainTabs/AppRouteDestination.swift"

    /// 탭·시트 스택에 놓이고 불러오는 중 → 내용으로 바뀌는 화면.
    private static let phaseScreens = [
        "HighlightDetail/HighlightDetailView.swift",
        "ActionDetail/ActionDetailView.swift",
        "BookDetail/BookDetailView.swift",
        "Settings/SettingsView.swift",
        "AccountDelete/DeleteReasonView.swift",
        "MySentences/MySentencesView.swift",
        "Actions/ActionListView.swift",
        "Library/LibraryView.swift",
        "ReviewCard/ReviewCardView.swift",
    ]

    @Test(
        "SEO-209 V1 탭 스택 4곳(서재·해보기·문장·복습 카드) → NavigationStack(path: $model.path) 1번, .appRouteDestinations() 1번씩 / 상세 5개 화면은 Features 전체에서 AppRouteDestination.swift에서만 1번씩 만듦. 대조군: 같은 셈이 BookDetailView에서 ActionListView( 찾음"
    )
    func tabStacksPushRouteScreens() throws {
        for file in Self.tabStacks {
            let code = try Self.code(file)
            #expect(
                DSSource.regexCount(of: #"NavigationStack\(\s*path:\s*\$model\.path\s*\)"#, in: code) == 1, "\(file)")
            #expect(DSSource.count(of: ".appRouteDestinations()", in: code) == 1, "\(file)")
        }

        let files = try CopySupport.swiftFiles(under: CopySupport.featuresURL)
        for screen in Self.routeScreens {
            var places: [String] = []
            for file in files {
                let count = DSSource.callCount(of: screen.name, in: DSSource.codeWithoutStrings(try Self.source(file)))
                places += Array(repeating: file, count: count)
            }
            #expect(places == [Self.routeDestination], "\(screen.name): \(places)")
        }

        // 대조군: 같은 셈이 다른 화면 파일 안의 화면 만들기를 찾는다.
        let bookDetail = DSSource.codeWithoutStrings(try Self.source("BookDetail/BookDetailView.swift"))
        #expect(DSSource.callCount(of: "ActionListView", in: bookDetail) >= 1)
    }

    @Test(
        "SEO-209 V2 상세 5개 화면 파일에 NavigationStack 0번(부른 탭 스택에 쌓임), .navigationBarBackButtonHidden( Features 전체에서 DeleteReasonView.swift에만 1번(지우는 중 못 떠남). 대조군: 같은 셈이 BookPickerSheet.swift에서 NavigationStack 1번"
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
        #expect(DSSource.wordCount(of: "NavigationStack", in: picker) == 1)
    }

    @Test(
        "SEO-209 V9 BookPickerSheet → NavigationStack(path: $model.path) 1번, .navigationDestination(for: BookPickerModel.Route.self) 1번, BookAddView( 1번, isPushed: true 1번. 대조군: LibraryView에 BookAddView( 1번(빈 서재 시작 모드 시트), isPushed: true 0번"
    )
    func bookPickerSheetPushesBookAdd() throws {
        let picker = try Self.code("BookPicker/BookPickerSheet.swift")
        #expect(DSSource.regexCount(of: #"NavigationStack\(\s*path:\s*\$model\.path\s*\)"#, in: picker) == 1)
        #expect(DSSource.count(of: ".navigationDestination(for: BookPickerModel.Route.self)", in: picker) == 1)
        #expect(DSSource.callCount(of: "BookAddView", in: picker) == 1)
        #expect(DSSource.regexCount(of: #"isPushed:\s*true"#, in: picker) == 1)

        // 대조군: 책이 하나도 없는 서재는 책 추가를 시트로 띄운다.
        let library = try Self.code("Library/LibraryView.swift")
        #expect(DSSource.callCount(of: "BookAddView", in: library) == 1)
        #expect(DSSource.regexCount(of: #"isPushed:\s*true"#, in: library) == 0)
    }

    @Test(
        "SEO-209 V10 스택에 놓이는 화면 9개(문장·해보기·책 상세, 설정, 계정 삭제 사유, 문장·해보기 목록, 서재, 복습 카드) → 파일마다 .dsPhaseTransition( 1번 이상. 대조군: 같은 셈이 ReviewView·ActionSuggestView·SummaryView에서 1번 이상"
    )
    func stackScreensUsePhaseTransition() throws {
        for file in Self.phaseScreens {
            #expect(DSSource.count(of: ".dsPhaseTransition(", in: try Self.code(file)) >= 1, "\(file)")
        }

        // 대조군: 이미 옮긴 화면.
        for file in [
            "Review/ReviewView.swift", "ActionSuggest/ActionSuggestView.swift", "Summary/SummaryView.swift",
        ] {
            #expect(DSSource.count(of: ".dsPhaseTransition(", in: try Self.code(file)) >= 1, "\(file)")
        }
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
