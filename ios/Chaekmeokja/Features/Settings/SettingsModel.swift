import APIClient
import Foundation
import Observation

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

    private let meAPI: any MeAPI
    private let urlOpener: any URLOpening
    private let bundle: Bundle
    private let settingsAPI: any SettingsAPI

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
        settingsAPI: any SettingsAPI = NoSettingsAPI()
    ) {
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

    /// "복습 알림 받기".
    func setReviewEnabled(_ isOn: Bool) async {
        reviewEnabled = isOn
        await send(SettingsChange(reviewEnabled: isOn))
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
