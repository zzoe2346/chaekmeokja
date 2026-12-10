import Foundation
import Testing

/// 실패를 알림창 대신 화면 안 오류로 보이기(SEO-230)의 화면 배치. 띄워 보는 도구가 없어 앱 소스와 카탈로그로 본다.
/// 문구와 상태는 `InlineErrorModelTests`가 화면 모델로 본다.
@Suite
struct InlineErrorSourceTests {
    private typealias Source = InlineErrorSource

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
        AllowedAlert(
            file: "HighlightDetail/HighlightDetailView.swift", token: "deleteConfirmTitle", mustRemain: true),
        AllowedAlert(
            file: "AccountDelete/DeleteReasonView.swift", token: "accountDeleteConfirmTitle", mustRemain: true),
        AllowedAlert(file: "Review/ReviewView.swift", token: "reviewDeleteManualConfirm", mustRemain: true),
        // 막힘 안내
        AllowedAlert(file: "Reading/ReadingView.swift", token: "photoLimitText", mustRemain: true),
        AllowedAlert(file: "Capture/CaptureView.swift", token: "photoLimitText", mustRemain: true),
        AllowedAlert(file: "Settings/SettingsView.swift", token: "agreementUploadingTitle", mustRemain: true),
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

    // MARK: V6 404 화면

    @Test(
        "SEO-230 V6 BookDetailView·ActionDetailView의 case .notFound → DSEmptyState( 하나, notFoundMessage, 아이콘 \"trash\", 버튼·클로저 없음. Features에 .bookDetailBack·.actionDetailBack·.commonBack 0번"
    )
    func notFoundStateHasNoButton() throws {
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

    // MARK: V10 남는 알림창

    @Test(
        "SEO-230 V10 Features의 .alert( 마다 → 확인·막힘 안내 허용 목록에 듦, cancelErrorMessage·deleteError·pageError·editor.error 알림창 0개. 대조군: 허용 목록의 확인·막힘 안내 알림창은 모두 1개 이상 남음"
    )
    func onlyConfirmAndBlockedAlertsRemain() throws {
        let alerts = try Self.featureAlerts()
        try #require(!alerts.isEmpty)

        for alert in alerts {
            let matches = Self.allowedAlerts.filter { alert.file == $0.file && alert.arguments.contains($0.token) }
            #expect(matches.count >= 1, "\(alert.file): \(alert.arguments)")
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
}
