import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 독서를 마친 뒤 감상 단계(SEO-208) 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights` 한 번의 입력.
struct SummaryFeelingListCall: Sendable, Equatable {
    let bookId: String?
    let query: String?
    let cursor: String?
}

/// `GET /highlights` 가짜. 커서마다 정한 쪽을 돌려준다(첫 쪽은 커서 nil). 정하지 않은 커서는 500.
/// 받은 입력을 `calls`, 부른 것을 `log`에 `"GET /highlights"`로 남긴다.
final class SummaryFeelingFakeHighlightsAPI: HighlightsAPI, Sendable {
    private struct State {
        var pages: [String: Result<HighlightPage, APIError>]
        var calls: [SummaryFeelingListCall] = []
    }

    private static let firstPageKey = "<first>"

    private let state: Mutex<State>
    let log: SummaryCallLog

    /// `first`는 커서 없이 받는 첫 쪽, `more`는 커서별 다음 쪽.
    init(
        log: SummaryCallLog, first: Result<HighlightPage, APIError>,
        more: [String: Result<HighlightPage, APIError>] = [:]
    ) {
        var pages = more
        pages[Self.firstPageKey] = first
        self.log = log
        self.state = Mutex(State(pages: pages))
    }

    /// 받은 입력, 받은 순서대로.
    var calls: [SummaryFeelingListCall] {
        state.withLock { $0.calls }
    }

    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        let result = state.withLock { state -> Result<HighlightPage, APIError> in
            state.calls.append(SummaryFeelingListCall(bookId: bookId, query: query, cursor: cursor))
            return state.pages[cursor ?? Self.firstPageKey] ?? .failure(SummaryFeelingFixtures.serverError)
        }
        log.record("GET /highlights")
        return try result.get()
    }
}

enum SummaryFeelingFixtures {
    static let serverError = SummaryFixtures.serverError
    static let offline = SummaryFixtures.offline
    static let permissionNotice = "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요"

    /// 세션의 책(`SummaryFixtures.session()`의 bookId).
    static let book = HighlightBookLabel(id: SummaryFixtures.bookId, title: SummaryFixtures.bookTitle)

    /// 지난 독서에서 남긴 문장(가장 오래됨).
    static let olderText = "지난 독서에서 남긴 문장"
    /// 이번 독서에서 먼저 남긴 문장.
    static let firstText = "작은 습관이 큰 차이를 만든다"
    /// 이번 독서에서 나중에 남긴 문장(가장 최신).
    static let secondText = "새는 알에서 나오려고 투쟁한다"

    static func date(_ text: String) -> Date {
        MySentencesFixtures.date(text)
    }

    static func highlight(id: String, text: String, savedAt: String) -> Highlight {
        Highlight(id: id, text: text, page: nil, savedAt: date(savedAt), book: book)
    }

    static let hl1 = highlight(id: "hl_1", text: olderText, savedAt: "2026-11-20T01:00:00Z")
    static let hl2 = highlight(id: "hl_2", text: firstText, savedAt: "2026-11-27T10:10:00Z")
    static let hl3 = highlight(id: "hl_3", text: secondText, savedAt: "2026-11-27T10:20:00Z")

    /// 서버처럼 최신순 한 쪽.
    static func page(_ items: [Highlight], next: String? = nil) -> HighlightPage {
        HighlightPage(items: items, nextCursor: next)
    }

    /// 이 책의 문장 목록 첫 쪽(최신순, 다음 쪽 없음): hl_3, hl_2, hl_1.
    static var newestFirst: HighlightPage {
        page([hl3, hl2, hl1])
    }

    /// hl_1·hl_2·hl_3을 아는 감상 서버 가짜. 감상은 없다.
    static func server() -> FeelingFakeHighlightServer {
        FeelingFakeHighlightServer(
            FeelingFixtures.detail(id: hl1.id, text: hl1.text),
            FeelingFixtures.detail(id: hl2.id, text: hl2.text),
            FeelingFixtures.detail(id: hl3.id, text: hl3.text)
        )
    }

    static func summary(savedCount: Int, askNotification: Bool = false) -> SessionSummary {
        SummaryFixtures.summary(savedCount: savedCount, askNotification: askNotification)
    }

    static func config(feelingMemoMaxLength: Int?) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            feelingMemoMaxLength: feelingMemoMaxLength
        )
    }

    /// 좋아요가 보내는 본문.
    static func acceptChange(reviewTime: String) -> SettingsChange {
        SummaryNotifyFixtures.acceptChange(reviewTime: reviewTime)
    }

    /// 나중에·내림·거절이 보내는 본문.
    static var askedOnlyChange: SettingsChange {
        SettingsChange(notificationAsked: true)
    }
}

/// 감상 단계와 알림 묻기 가짜를 모두 붙인 `SummaryModel` 하나.
/// 호출은 `log`, 문장 목록은 `highlightsAPI`, 감상 저장은 `server`, 닫기는 `closes`에 남는다.
@MainActor
struct SummaryFeelingHarness {
    let model: SummaryModel
    let store: DataStore
    let log: SummaryCallLog
    let summaryAPI: SummaryFakeSummaryAPI
    let sessionAPI: SummaryFakeSessionAPI
    let highlightsAPI: SummaryFeelingFakeHighlightsAPI
    let server: FeelingFakeHighlightServer
    let meAPI: SummaryNotifyFakeMeAPI
    let settingsAPI: SummaryNotifyFakeSettingsAPI
    let authorizer: SettingsPermissionFakeAuthorizer
    let push: SettingsPermissionFakePush
    let closes: ActionCloseRecorder

    init(
        summary: SessionSummary,
        session: [ActionReply<ReadingSession>] = [.success(SummaryFixtures.session())],
        firstPage: Result<HighlightPage, APIError> = .success(SummaryFeelingFixtures.newestFirst),
        morePages: [String: Result<HighlightPage, APIError>] = [:],
        settings: [ActionReply<UserSettings>] = [.success(SummaryNotifyFixtures.settings())],
        authorizer: SettingsPermissionFakeAuthorizer = SettingsPermissionFakeAuthorizer(status: .notDetermined),
        config: AppConfig? = SummaryFeelingFixtures.config(feelingMemoMaxLength: 500),
        isRevisit: Bool = false
    ) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let push = SettingsPermissionFakePush()
        let summaryAPI = SummaryFakeSummaryAPI(log: log, [.success(summary)])
        let sessionAPI = SummaryFakeSessionAPI(log: log, session)
        let bookDetailAPI = SummaryFakeBookDetailAPI(log: log, [.success(SummaryFixtures.book())])
        let highlightsAPI = SummaryFeelingFakeHighlightsAPI(log: log, first: firstPage, more: morePages)
        let server = SummaryFeelingFixtures.server()
        let meAPI = SummaryNotifyFakeMeAPI(log: log, [.success(SummaryNotifyFixtures.me(reviewEnabled: false))])
        let settingsAPI = SummaryNotifyFakeSettingsAPI(log: log, settings)
        let store = DataStore(
            highlightsAPI: highlightsAPI,
            highlightDetailAPI: server,
            bookDetailAPI: bookDetailAPI,
            highlightFeelingAPI: server
        )
        self.log = log
        self.closes = closes
        self.push = push
        self.summaryAPI = summaryAPI
        self.sessionAPI = sessionAPI
        self.highlightsAPI = highlightsAPI
        self.server = server
        self.meAPI = meAPI
        self.settingsAPI = settingsAPI
        self.authorizer = authorizer
        self.store = store
        self.model = SummaryModel(
            sessionId: SummaryFixtures.sessionId,
            summaryAPI: summaryAPI,
            sessionAPI: sessionAPI,
            store: store,
            onClose: { notice in closes.record(notice) },
            meAPI: meAPI,
            settingsAPI: settingsAPI,
            notificationAuthorizer: authorizer,
            registerPush: {
                log.record("register push")
                push.register()
            },
            config: { config },
            isRevisit: isRevisit
        )
    }

    /// 화면을 띄우고 `onAppear()`가 끝나기를 기다린다(감상할 문장과 알림 묻기 판단까지).
    static func appeared(
        summary: SessionSummary,
        session: [ActionReply<ReadingSession>] = [.success(SummaryFixtures.session())],
        firstPage: Result<HighlightPage, APIError> = .success(SummaryFeelingFixtures.newestFirst),
        morePages: [String: Result<HighlightPage, APIError>] = [:],
        settings: [ActionReply<UserSettings>] = [.success(SummaryNotifyFixtures.settings())],
        authorizer: SettingsPermissionFakeAuthorizer = SettingsPermissionFakeAuthorizer(status: .notDetermined),
        config: AppConfig? = SummaryFeelingFixtures.config(feelingMemoMaxLength: 500),
        isRevisit: Bool = false
    ) async -> SummaryFeelingHarness {
        let harness = SummaryFeelingHarness(
            summary: summary, session: session, firstPage: firstPage, morePages: morePages, settings: settings,
            authorizer: authorizer, config: config, isRevisit: isRevisit)
        await harness.model.onAppear()
        return harness
    }
}
