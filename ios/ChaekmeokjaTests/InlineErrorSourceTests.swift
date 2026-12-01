import Foundation
import Testing

/// 실패를 알림창 대신 화면 안 오류로 보이기(SEO-230)의 화면 배치. 띄워 보는 도구가 없어 앱 소스와 카탈로그로 본다.
/// 문구와 상태는 `InlineErrorModelTests`가 화면 모델로 본다.
@Suite
struct InlineErrorSourceTests {
    private typealias Source = InlineErrorSource

    private static let readingView = "Chaekmeokja/Features/Reading/ReadingView.swift"
    private static let highlightView = "Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift"
    private static let bookView = "Chaekmeokja/Features/BookDetail/BookDetailView.swift"
    private static let actionView = "Chaekmeokja/Features/ActionDetail/ActionDetailView.swift"
    private static let deleteReasonView = "Chaekmeokja/Features/AccountDelete/DeleteReasonView.swift"
    private static let launchFailedView = "Chaekmeokja/Features/Launch/LaunchFailedView.swift"
    private static let rootView = "Chaekmeokja/App/RootView.swift"
    private static let bookPickerSheet = "Chaekmeokja/Features/BookPicker/BookPickerSheet.swift"

    /// 남아도 되는 알림창: 파일(`Features/` 기준)과 그 `.alert(` 인자에 든 글자.
    private struct AllowedAlert {
        let file: String
        let token: String
        /// 이 이슈에서 그대로 남아야 하는지(대조군). 쪽수 입력 알림창은 다른 이슈(SEO-233)가 지울 수 있다.
        let mustRemain: Bool
    }

    private static let allowedAlerts: [AllowedAlert] = [
        // 확인
        AllowedAlert(file: "Reading/ReadingView.swift", token: "readingCancelConfirmTitle", mustRemain: true),
        AllowedAlert(file: "Settings/SettingsView.swift", token: "settingsLogoutConfirmTitle", mustRemain: true),
        AllowedAlert(file: "BookDetail/BookDetailView.swift", token: "deleteConfirmTitle", mustRemain: true),
        AllowedAlert(file: "ActionDetail/ActionDetailView.swift", token: "actionDetailDeleteTitle", mustRemain: true),
        AllowedAlert(
            file: "HighlightDetail/HighlightDetailView.swift", token: "deleteConfirmTitle", mustRemain: true),
        AllowedAlert(
            file: "AccountDelete/DeleteReasonView.swift", token: "accountDeleteConfirmTitle", mustRemain: true),
        AllowedAlert(file: "Review/ReviewView.swift", token: "reviewDeleteManualConfirm", mustRemain: true),
        // 막힘 안내
        AllowedAlert(file: "Reading/ReadingView.swift", token: "photoLimitText", mustRemain: true),
        AllowedAlert(file: "Capture/CaptureView.swift", token: "photoLimitText", mustRemain: true),
        AllowedAlert(file: "Settings/SettingsView.swift", token: "settingsLogoutBlockedTitle", mustRemain: true),
        AllowedAlert(file: "Agreement/AgreementView.swift", token: "agreementUploadingTitle", mustRemain: true),
        AllowedAlert(file: "BookDetail/BookDetailView.swift", token: "openSessionAlert", mustRemain: true),
        AllowedAlert(file: "Settings/SettingsView.swift", token: "settingsContactNoMailTitle", mustRemain: true),
        // 예외: DEBUG 개발용 로그인, 쪽수 입력(SEO-233이 고치기 시트로 옮긴다)
        AllowedAlert(file: "SignIn/SignInView.swift", token: "\"개발용 로그인\"", mustRemain: true),
        AllowedAlert(
            file: "HighlightDetail/HighlightDetailView.swift", token: "highlightPageAlertTitle", mustRemain: false),
    ]

    /// `Features/` 아래 파일마다 `.alert(` 인자들.
    private static func featureAlerts() throws -> [(file: String, arguments: String)] {
        try MovedCopy.swiftFiles(in: "Chaekmeokja/Features").flatMap { path in
            let file = String(path.dropFirst(Source.features.count))
            return Source.alertArguments(in: try MovedCopy.code(path)).map { (file: file, arguments: $0) }
        }
    }

    // MARK: V1 독서 취소 실패

    @Test(
        "SEO-230 V1 ReadingView → cancelErrorMessage를 띄우는 .alert( 0개, .dsBottomBar 내용에 DSInlineError(가 cancelErrorMessage로 있고 찍기 버튼보다 위. 대조군: 취소 확인·사진 한도 알림창은 그대로"
    )
    func readingCancelErrorIsInlineAboveBar() throws {
        let view = try MovedCopy.code(Self.readingView)
        let alerts = Source.alertArguments(in: view)

        #expect(alerts.filter { $0.contains("cancelErrorMessage") }.isEmpty)
        let bar = try #require(MovedCopy.block(after: ".dsBottomBar", in: view))
        let content = Source.expanded(bar, in: view)
        #expect(content.contains("DSInlineError("))
        #expect(Source.appears("DSInlineError(", before: "openCamera()", in: content))
        #expect(Source.linesContaining("DSInlineError(", mention: "cancelErrorMessage", in: view).contains(true))

        // 대조군
        #expect(alerts.filter { $0.contains("readingCancelConfirmTitle") }.count == 1)
        #expect(alerts.filter { $0.contains("photoLimitText") }.count == 1)
    }

    // MARK: V2 상세 지우기 실패

    @Test(
        "SEO-230 V2 HighlightDetailView·BookDetailView·ActionDetailView → deleteError를 띄우는 .alert( 0개, 내용(loaded) 맨 위에 deleteError의 DSInlineError(. 대조군: 세 곳 지우기 확인 알림창은 그대로"
    )
    func detailDeleteErrorIsInlineAtTop() throws {
        // 파일, 내용 맨 위 것보다 먼저 나와야 할 표시, 지우기 확인 알림창 글자
        let screens = [
            (Self.highlightView, "detail.text", "deleteConfirmTitle"),
            (Self.bookView, "headerRow", "deleteConfirmTitle"),
            (Self.actionView, "actionCard", "actionDetailDeleteTitle"),
        ]
        for (path, firstContent, confirm) in screens {
            let view = try MovedCopy.code(path)
            let alerts = Source.alertArguments(in: view)

            #expect(alerts.filter { $0.contains("deleteError") }.isEmpty, "\(path)")
            let loaded = try #require(MovedCopy.block(after: "var loaded: some View", in: view), "\(path)")
            let content = Source.expanded(loaded, in: view)
            #expect(Source.appears("DSInlineError(", before: firstContent, in: content), "\(path)")
            let linked = Source.linesContaining("DSInlineError(", mention: "deleteError", in: view)
            #expect(linked.contains(true), "\(path)")

            // 대조군
            #expect(alerts.filter { $0.contains(confirm) }.count == 1, "\(path)")
        }
    }

    // MARK: V4 계정 지우기 실패

    @Test(
        "SEO-230 V4 DeleteReasonView → DSToast( 0번, .safeAreaBar(edge: .bottom) 안에 banner의 DSInlineError(. 대조군: 같은 막대에 \"계속\"(accountDeleteContinue), 계정 지우기 확인 알림창은 그대로"
    )
    func accountDeleteErrorIsInsideBottomBar() throws {
        let view = try MovedCopy.code(Self.deleteReasonView)

        #expect(MovedCopy.count(of: "DSToast(", in: view) == 0)
        #expect(MovedCopy.count(of: ".dsToast(", in: view) == 0)
        let bar = try #require(MovedCopy.block(after: ".safeAreaBar(edge: .bottom)", in: view))
        #expect(bar.contains("DSInlineError("))
        #expect(Source.linesContaining("DSInlineError(", mention: "banner", in: bar).contains(true))

        // 대조군
        #expect(bar.contains(".accountDeleteContinue"))
        #expect(Source.alertArguments(in: view).filter { $0.contains("accountDeleteConfirmTitle") }.count == 1)
    }

    // MARK: V5 책 상세 문장 칸만 실패

    @Test(
        "SEO-230 V5 BookDetailView 내용의 if model.showsHighlightsFailure 칸 → \"문장을 불러오지 못했어요\"와 retryHighlights(). 대조군: 그 칸 밖 문장 줄(showsHighlights)에는 그 문구 없음"
    )
    func bookHighlightsFailureSitsInSection() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.bookView)
        let loaded = try #require(MovedCopy.block(after: "var loaded: some View", in: view))
        let content = Source.expanded(loaded, in: view)
        let failure = try #require(MovedCopy.block(after: "if model.showsHighlightsFailure", in: content))

        #expect(MovedCopy.shownCount(of: "문장을 불러오지 못했어요", in: failure, symbols: symbols) >= 1)
        #expect(failure.contains("retryHighlights()"))

        // 대조군
        let rows = try #require(MovedCopy.block(after: "if model.showsHighlights {", in: content))
        #expect(MovedCopy.shownCount(of: "문장을 불러오지 못했어요", in: rows, symbols: symbols) == 0)
    }

    // MARK: V6 404 화면

    @Test(
        "SEO-230 V6 BookDetailView·ActionDetailView의 case .notFound → DSEmptyState( 하나, notFoundMessage, 아이콘 \"trash\", 버튼·클로저 없음. Features에 .bookDetailBack·.actionDetailBack·.commonBack 0번"
    )
    func notFoundStateHasNoButton() throws {
        for path in [Self.bookView, Self.actionView] {
            let view = try MovedCopy.code(path)
            let empty = try #require(
                Source.firstCall(named: "DSEmptyState", after: "case .notFound:", in: view), "\(path)")

            #expect(empty.contains("notFoundMessage"), "\(path)")
            #expect(empty.contains("systemImage: \"trash\""), "\(path)")
            #expect(!empty.contains("{"), "\(path)")
            #expect(!empty.contains("Button"), "\(path)")
            #expect(!empty.contains("dismiss()"), "\(path)")
        }

        for path in try MovedCopy.swiftFiles(in: "Chaekmeokja/Features") {
            let source = try MovedCopy.code(path)
            for symbol in [".bookDetailBack", ".actionDetailBack", ".commonBack"] {
                #expect(MovedCopy.count(of: symbol, in: source) == 0, "\(path) \(symbol)")
            }
        }
    }

    @Test(
        "SEO-230 V6 카탈로그 → common.back 키 없음, ko 값에 \"돌아가기\"가 든 키 0개. 대조군: 같은 셈이 \"다시 해 보기\"(error.retry)는 찾음"
    )
    func catalogHasNoBackKey() throws {
        let catalog = try CopySupport.loadCatalog()

        #expect(catalog.koValues["common.back"] == nil)
        #expect(try MovedCopy.catalogKeys(containing: "돌아가기").isEmpty)

        // 대조군
        #expect(try MovedCopy.catalogKeys(containing: "다시 해 보기").contains("error.retry"))
    }

    // MARK: V7 시작 실패 본문

    @Test(
        "SEO-230 V7 RootView의 LaunchFailedView( → appModel.launchFailedMessage를 넘김, LaunchFailedView의 LoadFailedState( → message: 인자. 대조군: 제목은 .launchFailedTitle 그대로"
    )
    func launchFailedViewShowsModelMessage() throws {
        let root = try MovedCopy.code(Self.rootView)
        let launches = MovedCopy.calls(named: "LaunchFailedView", in: root)
        try #require(launches.count == 1)
        #expect(launches[0].contains("launchFailedMessage"))
        #expect(launches[0].contains("message:"))

        let view = try MovedCopy.code(Self.launchFailedView)
        let states = MovedCopy.calls(named: "LoadFailedState", in: view)
        try #require(states.count == 1)
        #expect(states[0].contains("message:"))

        // 대조군
        #expect(states[0].contains(".launchFailedTitle"))
    }

    // MARK: V8 책 고르기 실패

    @Test(
        "SEO-230 V8 BookPickerSheet → model.retry()를 부르는 줄은 모두 isLoadFailed 갈래 안, 그 버튼은 ErrorText.retry(또는 LoadFailedState). 대조군: 당겨서 새로 고침 refresh()는 그대로"
    )
    func bookPickerRetryButton() throws {
        let sheet = try MovedCopy.code(Self.bookPickerSheet)

        let linked = Source.linesContaining("model.retry()", mention: "isLoadFailed", in: sheet)
        #expect(!linked.isEmpty)
        #expect(linked.allSatisfy { $0 })
        let buttons = MovedCopy.calls(named: "Button", in: sheet).filter { $0.contains("model.retry()") }
        let states = MovedCopy.calls(named: "LoadFailedState", in: sheet).filter { $0.contains("model.retry()") }
        #expect(buttons.count + states.count >= 1)
        #expect(buttons.allSatisfy { $0.contains("ErrorText.retry") })

        // 대조군
        #expect(MovedCopy.count(of: "model.refresh()", in: sheet) >= 1)
    }

    // MARK: V10 남는 알림창

    @Test(
        "SEO-230 V10 Features의 .alert( 마다 → 확인·막힘 안내 허용 목록에 듦, cancelErrorMessage·deleteError·pageError·editor.error 알림창 0개. 대조군: 허용 목록의 확인·막힘 안내 알림창은 모두 1개 이상 남음"
    )
    func onlyConfirmAndBlockedAlertsRemain() throws {
        let alerts = try Self.featureAlerts()
        try #require(!alerts.isEmpty)

        for alert in alerts {
            let matches = Self.allowedAlerts.filter { alert.file == $0.file && alert.arguments.contains($0.token) }
            #expect(matches.count == 1, "\(alert.file): \(alert.arguments)")
        }
        for removed in ["cancelErrorMessage", "deleteError", "pageError", "editor.error"] {
            #expect(alerts.filter { $0.arguments.contains(removed) }.isEmpty, "\(removed)")
        }

        // 대조군: 확인·막힘 안내는 남는다
        for allowed in Self.allowedAlerts where allowed.mustRemain {
            let count = alerts.filter { $0.file == allowed.file && $0.arguments.contains(allowed.token) }.count
            #expect(count >= 1, "\(allowed.file) \(allowed.token)")
        }
    }

    @Test(
        "SEO-230 V10 FeelingSection·FeelingStepView → editor.error 알림창 0개, editor.error를 .dsToast(로 보임. 대조군: 감정 고르기(toggleEmotion) 1번 그대로"
    )
    func feelingErrorIsToast() throws {
        for path in [
            "Chaekmeokja/Features/Feeling/FeelingSection.swift", "Chaekmeokja/Features/Feeling/FeelingStepView.swift",
        ] {
            let view = try MovedCopy.code(path)

            #expect(Source.alertArguments(in: view).isEmpty, "\(path)")
            let toasts = Source.arguments(of: ".dsToast(", in: view)
            #expect(toasts.contains { $0.contains("editor.error") }, "\(path)")

            // 대조군
            #expect(MovedCopy.count(of: "toggleEmotion(", in: view) == 1, "\(path)")
        }
    }
}
