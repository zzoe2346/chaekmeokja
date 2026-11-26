import APIClient
import Foundation
import Synchronization
import UserNotifications

@testable import Chaekmeokja

/// 독서 완료 요약(S11)의 알림 묻기 테스트가 쓰는 가짜와 도우미.

/// `GET /me` 가짜. 응답을 줄 세우고(문 `gate`도 됨), 부를 때마다 `log`에 `"GET /me"`를 남긴다.
final class SummaryNotifyFakeMeAPI: MeAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<Me>
        var callCount = 0
    }

    private let state: Mutex<State>
    let log: SummaryCallLog

    init(log: SummaryCallLog, _ replies: [ActionReply<Me>]) {
        self.log = log
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    var callCount: Int {
        state.withLock { $0.callCount }
    }

    func me() async throws -> Me {
        let reply = state.withLock { state -> ActionReply<Me> in
            state.callCount += 1
            return state.replies.next()
        }
        log.record("GET /me")
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

/// `PATCH /me/settings` 가짜. 응답을 줄 세우고(문 `gate`도 됨), 받은 본문을 `calls`, 부른 것을 `log`에 남긴다.
final class SummaryNotifyFakeSettingsAPI: SettingsAPI, Sendable {
    private struct State {
        var replies: ActionReplyQueue<UserSettings>
        var calls: [SettingsChange] = []
    }

    private let state: Mutex<State>
    let log: SummaryCallLog

    init(log: SummaryCallLog, _ replies: [ActionReply<UserSettings>]) {
        self.log = log
        self.state = Mutex(State(replies: ActionReplyQueue(replies)))
    }

    /// 받은 본문, 받은 순서대로.
    var calls: [SettingsChange] {
        state.withLock { $0.calls }
    }

    func updateSettings(_ change: SettingsChange) async throws -> UserSettings {
        let reply = state.withLock { state -> ActionReply<UserSettings> in
            state.calls.append(change)
            return state.replies.next()
        }
        log.record("PATCH /me/settings")
        await reply.gate?.wait()
        return try reply.result.get()
    }
}

enum SummaryNotifyFixtures {
    static let permissionNotice = "기기에서 알림이 꺼져 있어요. 설정에서 켤 수 있어요"
    static let saveError = "저장하지 못했어요. 다시 해 주세요"

    static let serverError = SummaryFixtures.serverError
    static let offline = SummaryFixtures.offline

    /// 이 기기의 시간대 이름.
    static var deviceTimeZone: String {
        TimeZone.current.identifier
    }

    /// 알림을 묻는 요약(처음 문장을 남긴 세션).
    static func askingSummary(savedCount: Int = 3) -> SessionSummary {
        SummaryFixtures.summary(savedCount: savedCount, askNotification: true)
    }

    static func me(reviewEnabled: Bool = false, reviewTime: String = "21:00") -> Me {
        SettingsScreenFixtures.me(reviewEnabled: reviewEnabled, reviewTime: reviewTime)
    }

    static func settings(reviewEnabled: Bool = true, reviewTime: String = "21:00") -> UserSettings {
        UserSettings(reviewEnabled: reviewEnabled, reviewTime: reviewTime, hidePreview: false)
    }

    static func config(reviewTimeStepMinutes: Int?) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            reviewTimeStepMinutes: reviewTimeStepMinutes
        )
    }

    /// 좋아요가 보내는 본문.
    static func acceptChange(reviewTime: String) -> SettingsChange {
        SettingsChange(reviewEnabled: true, reviewTime: reviewTime, timeZone: deviceTimeZone, notificationAsked: true)
    }

    /// 나중에·내림·거절이 보내는 본문.
    static var askedOnlyChange: SettingsChange {
        SettingsChange(notificationAsked: true)
    }
}

/// 알림 묻기 가짜를 붙인 `SummaryModel` 하나. 호출은 `log`(등록은 `"register push"`), 닫기는 `closes`에 남는다.
@MainActor
struct SummaryNotifyHarness {
    let model: SummaryModel
    let log: SummaryCallLog
    let summaryAPI: SummaryFakeSummaryAPI
    let meAPI: SummaryNotifyFakeMeAPI
    let settingsAPI: SummaryNotifyFakeSettingsAPI
    let authorizer: SettingsPermissionFakeAuthorizer
    let push: SettingsPermissionFakePush
    let closes: ActionCloseRecorder

    init(
        summary: [ActionReply<SessionSummary>] = [.success(SummaryNotifyFixtures.askingSummary())],
        me: [ActionReply<Me>] = [.success(SummaryNotifyFixtures.me())],
        settings: [ActionReply<UserSettings>] = [.success(SummaryNotifyFixtures.settings())],
        authorizer: SettingsPermissionFakeAuthorizer = SettingsPermissionFakeAuthorizer(status: .notDetermined),
        config: AppConfig? = nil
    ) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let push = SettingsPermissionFakePush()
        let summaryAPI = SummaryFakeSummaryAPI(log: log, summary)
        let sessionAPI = SummaryFakeSessionAPI(log: log, [.success(SummaryFixtures.session())])
        let bookDetailAPI = SummaryFakeBookDetailAPI(log: log, [.success(SummaryFixtures.book())])
        let meAPI = SummaryNotifyFakeMeAPI(log: log, me)
        let settingsAPI = SummaryNotifyFakeSettingsAPI(log: log, settings)
        self.log = log
        self.closes = closes
        self.push = push
        self.summaryAPI = summaryAPI
        self.meAPI = meAPI
        self.settingsAPI = settingsAPI
        self.authorizer = authorizer
        self.model = SummaryModel(
            sessionId: SummaryFixtures.sessionId,
            summaryAPI: summaryAPI,
            sessionAPI: sessionAPI,
            store: DataStore(bookDetailAPI: bookDetailAPI),
            onClose: { notice in closes.record(notice) },
            meAPI: meAPI,
            settingsAPI: settingsAPI,
            notificationAuthorizer: authorizer,
            registerPush: {
                log.record("register push")
                push.register()
            },
            config: { config }
        )
    }

    /// 화면을 띄우고 알림 묻기 판단(`GET /me`)까지 기다린다.
    static func appeared(
        summary: [ActionReply<SessionSummary>] = [.success(SummaryNotifyFixtures.askingSummary())],
        me: [ActionReply<Me>] = [.success(SummaryNotifyFixtures.me())],
        settings: [ActionReply<UserSettings>] = [.success(SummaryNotifyFixtures.settings())],
        authorizer: SettingsPermissionFakeAuthorizer = SettingsPermissionFakeAuthorizer(status: .notDetermined),
        config: AppConfig? = nil
    ) async -> SummaryNotifyHarness {
        let harness = SummaryNotifyHarness(
            summary: summary, me: me, settings: settings, authorizer: authorizer, config: config)
        await harness.model.onAppear()
        return harness
    }
}
