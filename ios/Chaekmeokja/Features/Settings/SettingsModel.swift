import APIClient
import Foundation
import Observation
import UIKit
import UserNotifications

/// 설정(S17). 모양은 `v2-Settings` 보드.
@MainActor
@Observable
final class SettingsModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    private(set) var phase: Phase = .loading
    private(set) var reviewEnabled = false
    private(set) var hidePreview = false
    /// 서버 값 `"HH:mm"`.
    private(set) var reviewTime = "21:00"
    private(set) var providers: [String] = []
    /// 가린 이메일. nil이면 이메일 줄이 없다.
    private(set) var emailMasked: String?
    /// 바꾸기 실패 띠. "바꾸지 못했어요. 다시 해 주세요" 또는 422의 서버 문구.
    private(set) var banner: String?
    /// 기기 알림이 꺼져 있다는 띠(`v2-SettingsBlocked` 위쪽).
    private(set) var showsPermissionBanner = false

    /// 알림 시간 휠이 펴져 있는지.
    private(set) var isTimePickerOpen = false
    /// 휠에서 고른 값.
    private(set) var pickerTime = ReviewTime(hour: 21, minute: 0)
    /// 휠을 편 뒤 사용자가 고른 적이 있는지.
    @ObservationIgnored private var didPickTime = false

    /// 로그아웃 확인 시트.
    private(set) var isLogoutConfirmPresented = false
    /// 로그아웃이 막힌 사진 수. nil이면 알림이 없다.
    private(set) var logoutBlockedCount: Int?

    static let permissionBannerText = "기기에서 알림이 꺼져 있어서 복습 알림을 보낼 수 없어요"

    private let meAPI: any MeAPI
    private let urlOpener: any URLOpening
    private let bundle: Bundle
    private let settingsAPI: any SettingsAPI
    private let notificationAuthorizer: any NotificationAuthorizing
    /// ④의 원격 알림 등록. 권한이 허락됐을 때만 부른다.
    private let registerPush: @MainActor () -> Void
    /// app-config `reviewTimeStepMinutes`. 없으면 1분 단위(코드에 정책 숫자를 두지 않는다).
    private let reviewTimeStepMinutes: Int?
    private let logout: @MainActor () async -> LogoutResult

    /// 서버가 마지막으로 확인한 값. 실패하면 화면을 이 값으로 되돌린다.
    @ObservationIgnored private var confirmed = UserSettings()
    /// 바꾸기 요청 줄의 끝. 다음 요청은 이것이 끝난 뒤 보낸다(spec Decisions "차례로 하나씩"). (위험: 동시성)
    @ObservationIgnored private var lastRequest: Task<Void, Never>?
    /// 줄에 선(보내는 중 포함) 요청 수.
    @ObservationIgnored private var queuedCount = 0

    init(
        meAPI: any MeAPI,
        urlOpener: any URLOpening,
        bundle: Bundle = .main,
        settingsAPI: any SettingsAPI = NoSettingsAPI(),
        notificationAuthorizer: any NotificationAuthorizing = NoNotificationAuthorizer(),
        registerPush: @escaping @MainActor () -> Void = {},
        reviewTimeStepMinutes: Int? = nil,
        logout: @escaping @MainActor () async -> LogoutResult = { .done }
    ) {
        self.logout = logout
        self.reviewTimeStepMinutes = reviewTimeStepMinutes
        self.notificationAuthorizer = notificationAuthorizer
        self.registerPush = registerPush
        self.meAPI = meAPI
        self.urlOpener = urlOpener
        self.bundle = bundle
        self.settingsAPI = settingsAPI
    }

    // MARK: 보이는 값

    /// "오후 9:00". 읽지 못한 값은 그대로 보인다.
    var reviewTimeText: String {
        ReviewTime(serverValue: reviewTime)?.displayText ?? reviewTime
    }

    /// 알림을 끄면 시간 줄이 흐리고 누르기 없음.
    var isTimeRowEnabled: Bool { reviewEnabled }

    /// "Apple로 로그인". 다른 공급자는 그 값 그대로.
    var providerText: String {
        let provider = providers.first ?? "apple"
        let name = provider == "apple" ? "Apple" : provider
        return "\(name)로 로그인"
    }

    var versionText: String {
        let version = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return "버전 \(version)"
    }

    // MARK: 불러오기

    /// S17이 보일 때 `GET /me`.
    func load() async {
        if phase != .loaded {
            phase = .loading
        }
        do {
            let me = try await meAPI.me()
            apply(me)
            phase = .loaded
            await refreshPermission()
        } catch {
            if phase != .loaded {
                phase = .failed
            }
        }
    }

    /// "다시 해 보기".
    func retry() async {
        phase = .loading
        await load()
    }

    private func apply(_ me: Me) {
        providers = me.providers
        emailMasked = me.emailMasked
        apply(me.settings)
    }

    private func apply(_ settings: UserSettings) {
        confirmed = settings
        show(settings)
    }

    private func show(_ settings: UserSettings) {
        reviewEnabled = settings.reviewEnabled
        reviewTime = settings.reviewTime
        hidePreview = settings.hidePreview
    }

    // MARK: 바꾸기

    /// "알림에서 문장 숨기기". 화면 값을 바로 바꾸고 `PATCH {hidePreview}`.
    func setHidePreview(_ isOn: Bool) async {
        hidePreview = isOn
        await send(SettingsChange(hidePreview: isOn))
    }

    /// "복습 알림 받기". 켤 때는 권한을 보고, 허락이면 ④ 등록 뒤 `PATCH {reviewEnabled: true, timeZone}`.
    /// 권한이 없으면 켜지 않는다(서버가 닿지 않는 푸시를 보내지 않게, spec Decisions).
    func setReviewEnabled(_ isOn: Bool) async {
        guard isOn else {
            reviewEnabled = false
            // 띠는 "켜졌는데 권한이 꺼짐"일 때만 보인다.
            showsPermissionBanner = false
            // 끈 알림의 시간은 저장하지 않고 휠을 접는다.
            isTimePickerOpen = false
            await send(SettingsChange(reviewEnabled: false))
            return
        }
        reviewEnabled = true
        let granted = await permissionGranted()
        // 묻는 동안 사용자가 다시 껐으면 그 선택을 따른다.
        guard reviewEnabled else { return }
        guard granted else {
            reviewEnabled = false
            showsPermissionBanner = true
            return
        }
        showsPermissionBanner = false
        // 등록이 실패해도 PATCH는 보낸다. 다시 시도는 ④의 규칙(토큰이 오면 등록).
        registerPush()
        await send(SettingsChange(reviewEnabled: true, timeZone: TimeZone.current.identifier))
    }

    // MARK: 알림 시간

    private var timeStep: Int {
        guard let step = reviewTimeStepMinutes, step > 0, step <= 60 else { return 1 }
        return step
    }

    /// 휠의 분 칸(0부터 단위씩).
    var minuteOptions: [Int] {
        Array(stride(from: 0, to: 60, by: timeStep))
    }

    var timeStepText: String {
        "\(timeStep)분 단위로 고를 수 있어요"
    }

    /// 시간 줄 누르기. 알림이 꺼져 있으면 아무것도 하지 않는다.
    func openTimePicker() {
        guard isTimeRowEnabled else { return }
        let current = ReviewTime(serverValue: reviewTime) ?? pickerTime
        // 단위에 맞지 않는 값은 그 시의 0분으로 보인다.
        let minute = current.minute % timeStep == 0 ? current.minute : 0
        pickerTime = ReviewTime(hour: current.hour, minute: minute)
        didPickTime = false
        isTimePickerOpen = true
    }

    func pickTime(_ time: ReviewTime) {
        pickerTime = time
        didPickTime = true
    }

    /// 휠 닫기(뒤로). 바뀐 경우에만 `PATCH {reviewTime, timeZone}`.
    func closeTimePicker() async {
        guard isTimePickerOpen else { return }
        isTimePickerOpen = false
        // 고르지 않았거나 서버 값과 같으면 보내지 않는다. 단위에 맞춰 보인 값만으로는 바꾸지 않는다.
        let value = pickerTime.serverValue
        guard didPickTime, value != reviewTime else { return }
        reviewTime = value
        await send(SettingsChange(reviewTime: value, timeZone: TimeZone.current.identifier))
    }

    /// 앱이 앞으로 올 때.
    func sceneBecameActive() async {
        await refreshPermission()
    }

    /// "설정 열기".
    func openNotificationSettings() {
        guard let url = URL(string: UIApplication.openNotificationSettingsURLString) else { return }
        urlOpener.open(url)
    }

    /// 묻지 않은 권한이면 묻는다. 허락(provisional 포함)이면 true.
    private func permissionGranted() async -> Bool {
        switch await notificationAuthorizer.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await notificationAuthorizer.requestAuthorization()) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }

    /// 알림이 켜졌는데 기기 권한이 꺼져 있으면 띠를 보인다. 토글은 서버 값 그대로.
    private func refreshPermission() async {
        guard reviewEnabled else {
            showsPermissionBanner = false
            return
        }
        let status = await notificationAuthorizer.authorizationStatus()
        showsPermissionBanner = status == .denied
    }

    func dismissBanner() {
        banner = nil
    }

    /// 앞 요청이 끝난 뒤 보낸다. 이 요청이 끝나면 돌아온다.
    private func send(_ change: SettingsChange) async {
        let previous = lastRequest
        queuedCount += 1
        // 화면을 닫아도 줄에 선 변경은 보낸다(약한 참조로 버리지 않는다).
        let request = Task {
            await previous?.value
            await self.perform(change)
        }
        lastRequest = request
        await request.value
    }

    private func perform(_ change: SettingsChange) async {
        defer { queuedCount -= 1 }
        let result: Result<UserSettings, any Error>
        do {
            result = .success(try await settingsAPI.updateSettings(change))
        } catch {
            result = .failure(error)
        }
        // 뒤에 기다리는 요청이 있으면 그 응답이 화면의 최종 값을 정한다.
        let isLast = queuedCount == 1
        switch result {
        case .success(let settings):
            confirmed = settings
            if isLast { show(settings) }
        case .failure(let error):
            banner = Self.failureText(error)
            if isLast { show(confirmed) }
        }
    }

    private static func failureText(_ error: any Error) -> String {
        if case APIError.server(status: 422, _, let message) = error {
            return message
        }
        return "바꾸지 못했어요. 다시 해 주세요"
    }

    // MARK: 로그아웃

    /// "로그아웃" 줄.
    func requestLogout() {
        isLogoutConfirmPresented = true
    }

    func cancelLogout() {
        isLogoutConfirmPresented = false
    }

    /// 시트의 빨간 "로그아웃".
    func confirmLogout() async {
        isLogoutConfirmPresented = false
        if case .blocked(let count) = await logout() {
            logoutBlockedCount = count
        }
    }

    var logoutBlockedMessage: String {
        "사진 \(logoutBlockedCount ?? 0)장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요."
    }

    func dismissLogoutBlocked() {
        logoutBlockedCount = nil
    }

    // MARK: 도움말

    func openTerms() { open(infoKey: "TermsURL") }
    func openPrivacy() { open(infoKey: "PrivacyURL") }
    func openSupport() { open(infoKey: "SupportURL") }

    private func open(infoKey: String) {
        guard let url = AppLinks.url(forInfoKey: infoKey, in: bundle) else { return }
        urlOpener.open(url)
    }
}

/// 설정 바꾸기 API가 없는 자리(미리 보기, 보기만 하는 테스트).
struct NoSettingsAPI: SettingsAPI {
    func updateSettings(_ change: SettingsChange) async throws -> UserSettings {
        throw APIError.unexpected(status: 0)
    }
}
