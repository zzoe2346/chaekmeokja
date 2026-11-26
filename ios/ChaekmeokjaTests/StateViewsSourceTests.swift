import Foundation
import Testing

/// 화면 전체 빈·에러·로딩 상태가 상태 컴포넌트를 쓰는지(SEO-171). 값과 동작은 `LoadFailedStateTests`가 보고,
/// 여기서는 화면이 그 컴포넌트에 이어졌는지를 소스(주석 줄 뺌)로 본다.
@Suite
struct StateViewsSourceTests {
    private static let features = StateViewsSupport.features

    /// 화면 전체 불러오기 실패를 그리는 파일(`Features/` 기준).
    private static let loadFailedScreens = [
        "Settings/SettingsView.swift",
        "ActionDetail/ActionDetailView.swift",
        "BookDetail/BookDetailView.swift",
        "ReviewCard/ReviewCardView.swift",
        "Library/LibraryView.swift",
        "Actions/ActionListView.swift",
        "HighlightDetail/HighlightDetailView.swift",
        "HighlightDetail/PhotoViewer.swift",
        "Review/ReviewView.swift",
        "MySentences/MySentencesView.swift",
        "Summary/SummaryView.swift",
        "Launch/LaunchFailedView.swift",
    ]

    @Test(
        """
        SEO-171 V2 Features 소스에 ContentUnavailableView를 쓰는 파일 0개, \
        LaunchFailedView는 LoadFailedState 1번에 제목 .launchFailedTitle과 wifi.slash. \
        대조군: Features에 DSEmptyState( 1번 이상, DSLoadingState() 1번 이상
        """
    )
    func featuresUseStateComponents() throws {
        let result = try StateViewsSupport.featuresUsingContentUnavailable()
        #expect(result.checked.count >= 30, "검사한 파일: \(result.checked.count)")
        #expect(result.offenders == [])

        let launch = try MovedCopy.code(Self.features + "Launch/LaunchFailedView.swift")
        let calls = MovedCopy.calls(named: "LoadFailedState", in: launch)
        #expect(calls.count == 1, "\(calls)")
        let call = try #require(calls.first)
        #expect(MovedCopy.count(of: ".launchFailedTitle", in: call) == 1, "\(call)")
        #expect(MovedCopy.count(of: "\"wifi.slash\"", in: call) == 1, "\(call)")

        var emptyStates = 0
        var loadingStates = 0
        for file in result.checked {
            let code = try MovedCopy.code(file)
            emptyStates += StateViewsSupport.callCount(of: "DSEmptyState", in: code)
            loadingStates += MovedCopy.count(of: "DSLoadingState()", in: code)
        }
        #expect(emptyStates >= 1)
        #expect(loadingStates >= 1)
    }

    @Test(
        """
        SEO-171 V13 화면 전체 에러가 있는 12개 화면마다 LoadFailedState( 1번 이상, \
        Features에서 DSErrorState(를 부르는 곳은 Shared/LoadFailedState.swift뿐, \
        오늘의 문장 카드의 LoadFailedState에 secondary 1번. 대조군: LoadFailedState.swift에 DSErrorState( 1번 이상
        """
    )
    func loadFailedScreensUseSharedState() throws {
        for path in Self.loadFailedScreens {
            let code = try MovedCopy.code(Self.features + path)
            #expect(StateViewsSupport.callCount(of: "LoadFailedState", in: code) >= 1, "\(path)")
        }

        let shared = Self.features + "Shared/LoadFailedState.swift"
        var directErrorStates: [String] = []
        for file in try MovedCopy.swiftFiles(in: "Chaekmeokja/Features") where file != shared {
            if StateViewsSupport.callCount(of: "DSErrorState", in: try MovedCopy.code(file)) > 0 {
                directErrorStates.append(file)
            }
        }
        #expect(directErrorStates == [])
        #expect(StateViewsSupport.callCount(of: "DSErrorState", in: try MovedCopy.code(shared)) >= 1)

        let card = try MovedCopy.code(Self.features + "ReviewCard/ReviewCardView.swift")
        let cardCalls = MovedCopy.calls(named: "LoadFailedState", in: card)
        #expect(cardCalls.filter { $0.contains("secondary:") }.count == 1, "\(cardCalls)")
    }

    @Test(
        """
        SEO-171 V9 작은 다시 해 보기 버튼을 둔 CaptureView·ReadingView·ActionSuggestView·BookDetailView·MySentencesView에 \
        ErrorText.retry 1번 이상씩. 대조군: ErrorText.retryLater만 쓴 글은 0번
        """
    )
    func smallRetryButtonsUseSharedKey() throws {
        for path in [
            "Capture/CaptureView.swift",
            "Reading/ReadingView.swift",
            "ActionSuggest/ActionSuggestView.swift",
            "BookDetail/BookDetailView.swift",
            "MySentences/MySentencesView.swift",
        ] {
            let code = try MovedCopy.code(Self.features + path)
            #expect(StateViewsSupport.retryButtonUses(in: code) >= 1, "\(path)")
        }

        let laterOnly = """
            Text(ErrorText.retryLater)
            // Button(ErrorText.retry) {}
            """
        #expect(StateViewsSupport.retryButtonUses(in: laterOnly) == 0)
        #expect(StateViewsSupport.retryButtonUses(in: "Button(ErrorText.retry) { retry() }") == 1)
    }

    @Test(
        """
        SEO-171 V5 ContentUnavailableView 검사 대조군: ContentUnavailableView 호출·.search가 든 글은 걸림, \
        주석 줄과 다른 이름 안의 글자와 DSEmptyState(는 넘김, 검사가 Features 아래 ReviewView·LaunchFailedView를 읽음
        """
    )
    func contentUnavailableCheckCatchesDirectUse() throws {
        let direct = """
            ContentUnavailableView {
                Label(title, systemImage: "books.vertical")
            } description: {
                Text(detail)
            }
            """
        #expect(StateViewsSupport.contentUnavailableUses(in: direct) == 1)
        #expect(StateViewsSupport.contentUnavailableUses(in: "ContentUnavailableView.search") == 1)
        #expect(StateViewsSupport.contentUnavailableUses(in: "ContentUnavailableView(title, systemImage: icon)") == 1)

        let allowed = """
            // ContentUnavailableView 대신 DSEmptyState를 쓴다
            DSEmptyState(title: title, systemImage: "books.vertical")
            MyContentUnavailableView()
            """
        #expect(StateViewsSupport.contentUnavailableUses(in: allowed) == 0)

        let result = try StateViewsSupport.featuresUsingContentUnavailable()
        #expect(result.checked.contains("Chaekmeokja/Features/Review/ReviewView.swift"))
        #expect(result.checked.contains("Chaekmeokja/Features/Launch/LaunchFailedView.swift"))
    }
}
