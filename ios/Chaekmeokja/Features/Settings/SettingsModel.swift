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

    private let meAPI: any MeAPI
    private let urlOpener: any URLOpening
    private let bundle: Bundle

    init(meAPI: any MeAPI, urlOpener: any URLOpening, bundle: Bundle = .main) {
        self.meAPI = meAPI
        self.urlOpener = urlOpener
        self.bundle = bundle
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
        reviewEnabled = settings.reviewEnabled
        reviewTime = settings.reviewTime
        hidePreview = settings.hidePreview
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
