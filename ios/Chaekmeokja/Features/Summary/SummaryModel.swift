import APIClient
import Foundation
import Observation

/// 독서 완료 요약(S11, `v2-Summary`).
@MainActor
@Observable
final class SummaryModel {
    typealias Phase = LoadPhase

    static var notFoundNotice: String { String(localized: .summaryNotFound) }
    static var actionsFootnote: String { String(localized: .summaryActionsFootnote) }

    private(set) var phase: Phase = .loading
    /// 받지 못하면 nil(제목 줄 없음).
    private(set) var bookTitle: String?
    private(set) var summary: SessionSummary?

    // 알림 시간 묻기(`v2-SummaryNotify`, ACT-06)
    private(set) var isNotifyAskPresented = false
    private(set) var notifyTime = ReviewTime(hour: 21, minute: 0)
    /// 시간 줄을 누르면 휠을 편다.
    private(set) var isNotifyWheelOpen = false
    private(set) var notifyError: String?
    /// 좋아요·나중에 요청이 도는 중. 그동안 둘 다 막는다. (위험: 동시성)
    private(set) var isNotifySaving = false
    /// 권한을 거절했을 때 요약 아래 안내.
    private(set) var permissionNotice: String?

    @ObservationIgnored private let sessionId: String
    @ObservationIgnored private let summaryAPI: any SessionSummaryAPI
    @ObservationIgnored private let sessionAPI: any SessionReadingAPI
    @ObservationIgnored private let bookDetailAPI: any BookDetailAPI
    @ObservationIgnored private let onClose: @MainActor (_ notice: String?) -> Void
    @ObservationIgnored private var didAppear = false
    @ObservationIgnored private var isLoading = false
    @ObservationIgnored private let meAPI: any MeAPI
    @ObservationIgnored private let settingsAPI: any SettingsAPI
    @ObservationIgnored private let notificationAuthorizer: any NotificationAuthorizing
    @ObservationIgnored private let registerPush: @MainActor () -> Void
    @ObservationIgnored private let config: @MainActor () -> AppConfig?
    /// 이 화면에서 알림 묻기를 한 번 시작했다. 다시 받은 요약으로 또 묻지 않는다.
    @ObservationIgnored private var didStartNotifyAsk = false

    init(
        sessionId: String,
        summaryAPI: any SessionSummaryAPI,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        onClose: @escaping @MainActor (_ notice: String?) -> Void,
        meAPI: any MeAPI = NoMeAPI(),
        settingsAPI: any SettingsAPI = NoSettingsAPI(),
        notificationAuthorizer: any NotificationAuthorizing = NoNotificationAuthorizer(),
        registerPush: @escaping @MainActor () -> Void = {},
        config: @escaping @MainActor () -> AppConfig? = { nil }
    ) {
        self.meAPI = meAPI
        self.settingsAPI = settingsAPI
        self.notificationAuthorizer = notificationAuthorizer
        self.registerPush = registerPush
        self.config = config
        self.sessionId = sessionId
        self.summaryAPI = summaryAPI
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.onClose = onClose
    }

    // MARK: 보이는 값

    private var savedCount: Int { summary?.savedCount ?? 0 }

    var titleText: String {
        savedCount > 0 ? String(localized: .summaryTitleSaved(savedCount)) : String(localized: .summaryTitleDone)
    }

    var readTimeText: String { ReadTime.text(seconds: summary?.readSeconds ?? 0) }
    var photoCountText: String { String(localized: .summaryPhotoCount(summary?.photoCount ?? 0)) }
    var savedCountText: String { String(localized: .summaryItemCount(savedCount)) }
    var actions: [SessionSummaryAction] { summary?.actions ?? [] }
    var showsActions: Bool { !actions.isEmpty }
    var actionCountText: String { String(localized: .summaryItemCount(actions.count)) }

    var statusTitle: String? {
        phase == .failed ? String(localized: .summaryFailedLoad) : nil
    }

    // MARK: 불러오기

    /// 화면이 뜰 때. 요약과 책 제목을 함께 받는다. 다시 나타나도 다시 부르지 않는다.
    func onAppear() async {
        guard !didAppear else { return }
        didAppear = true
        async let title: Void = loadBookTitle()
        await loadSummary()
        await title
    }

    /// "다시 해 보기". 책 제목을 못 받았으면 함께 다시 받는다(요약과 같이 실패했을 수 있다).
    func retry() async {
        guard bookTitle == nil else {
            await loadSummary()
            return
        }
        async let title: Void = loadBookTitle()
        await loadSummary()
        await title
    }

    private func loadSummary() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        phase = .loading
        do {
            summary = try await summaryAPI.summary(sessionId: sessionId)
            phase = .loaded
            await summaryDidLoad()
        } catch {
            // 화면이 내려가 취소된 것은 실패가 아니다. 다시 뜨면 다시 부른다.
            if Task.isCancelled {
                didAppear = false
                return
            }
            if case APIError.server(404, _, _) = error {
                onClose(Self.notFoundNotice)
            } else {
                phase = .failed
            }
        }
    }

    /// 요약을 그린 뒤. 처음 문장을 남긴 세션이면 알림 시간을 한 번 묻는다.
    private func summaryDidLoad() async {
        guard summary?.askNotification == true, !didStartNotifyAsk else { return }
        didStartNotifyAsk = true
        // 받지 못하면 켜져 있지 않은 것으로 보고 묻는다. 놓치면 다시 묻지 않으므로 묻는 쪽으로 틀린다.
        let me = try? await meAPI.me()
        if me?.settings.reviewEnabled == true {
            // 켠 사람에게 켜겠냐고 묻지 않는다.
            _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
            return
        }
        let time = me.flatMap { ReviewTime(serverValue: $0.settings.reviewTime) } ?? ReviewTime(hour: 21, minute: 0)
        notifyTime = timeStep.aligned(time)
        isNotifyAskPresented = true
    }

    // MARK: 알림 묻기

    private var timeStep: ReviewTimeStep { ReviewTimeStep(minutes: config()?.reviewTimeStepMinutes) }

    var notifyTimeText: String { notifyTime.displayText }
    var notifyMinuteOptions: [Int] { timeStep.minuteOptions }
    var notifyStepText: String { String(localized: .summaryNotifyStep(timeStep.text)) }

    static let notifySaveFailed = ErrorText.failed(.save)
    static var permissionDeniedNotice: String { String(localized: .summaryPermissionDenied) }

    func toggleNotifyWheel() {
        isNotifyWheelOpen.toggle()
    }

    func pickNotifyTime(_ time: ReviewTime) {
        notifyTime = time
    }

    /// "좋아요". S17 알림 켜기와 같은 권한 규칙. 허락이면 등록 뒤 시간과 함께 켠다.
    func acceptNotify() async {
        guard isNotifyAskPresented, !isNotifySaving else { return }
        isNotifySaving = true
        defer { isNotifySaving = false }
        notifyError = nil
        let granted = await NotificationPermission.granted(notificationAuthorizer)
        guard granted else {
            // 권한이 없으면 켜지 않는다(ios-settings와 같음). 물은 것만 남긴다.
            isNotifyAskPresented = false
            permissionNotice = Self.permissionDeniedNotice
            _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
            return
        }
        registerPush()
        let change = SettingsChange(
            reviewEnabled: true, reviewTime: notifyTime.serverValue, timeZone: TimeZone.current.identifier,
            notificationAsked: true)
        do {
            _ = try await settingsAPI.updateSettings(change)
            isNotifyAskPresented = false
        } catch {
            // 켜려던 사용자만 다시 할 기회를 준다. (위험: 부분실패)
            notifyError = Self.notifySaveFailed
        }
    }

    /// "나중에"와 시트 내림. 물은 것만 한 번 보내고, 실패해도 다시 보내지 않는다.
    func declineNotify() async {
        guard isNotifyAskPresented, !isNotifySaving else { return }
        isNotifyAskPresented = false
        isNotifySaving = true
        defer { isNotifySaving = false }
        _ = try? await settingsAPI.updateSettings(SettingsChange(notificationAsked: true))
    }

    private func loadBookTitle() async {
        guard let session = try? await sessionAPI.session(id: sessionId) else { return }
        bookTitle = try? await bookDetailAPI.bookDetail(id: session.bookId).title
    }

    // MARK: 나가기

    /// "확인". 실패 중에도 나갈 수 있다(갇히지 않게).
    func confirm() {
        onClose(nil)
    }
}
