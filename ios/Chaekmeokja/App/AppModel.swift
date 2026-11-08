import APIClient
import Foundation
import Observation

/// 앱 루트 상태와 시작 분기. 로그인 상태는 여기만 갖는다(spec Decisions).
@MainActor
@Observable
final class AppModel {
    private(set) var state: AppState = .launching
    var selectedTab: MainTab = .library
    /// 지금 쓰는 설정(받은 값, 받지 못했으면 기기에 둔 값).
    private(set) var config: AppConfig?

    /// `start()`가 도는 중이면 true. 겹친 호출은 무시한다.
    private var isStarting = false

    private let appVersion: String
    private let tokenStore: any TokenStore
    private let appConfigAPI: any AppConfigAPI
    private let meAPI: any MeAPI
    private let configStore: AppConfigStore
    private let urlOpener: any URLOpening

    init(
        appVersion: String,
        tokenStore: any TokenStore,
        appConfigAPI: any AppConfigAPI,
        meAPI: any MeAPI,
        configStore: AppConfigStore,
        urlOpener: any URLOpening
    ) {
        self.appVersion = appVersion
        self.tokenStore = tokenStore
        self.appConfigAPI = appConfigAPI
        self.meAPI = meAPI
        self.configStore = configStore
        self.urlOpener = urlOpener
    }

    /// 앱을 열 때와 "다시 해 보기"에 부른다.
    func start() async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        state = .launching
        let config: AppConfig
        do {
            config = try await appConfigAPI.appConfig()
            configStore.saveConfig(config)
        } catch {
            guard let stored = configStore.loadConfig() else {
                state = .launchFailed
                return
            }
            config = stored
        }
        self.config = config
        if AppVersion.isBelow(appVersion, minimum: config.minSupportedVersion) {
            state = .updateRequired
            return
        }
        guard tokenStore.load() != nil else {
            state = .signIn
            return
        }
        await routeSignedIn(config: config)
    }

    /// 화면 밖에서 온 인증 변화.
    func handle(_ event: AuthEvent) {
        switch event {
        case .loggedOut:
            configStore.clearConfirmedAgreements()
            // S19는 로그인과 상관없이 그대로 둔다.
            if state != .updateRequired {
                state = .signIn
            }
        }
    }

    /// S19 "앱 스토어에서 업데이트".
    func openAppStore() {
        guard let url = AppLinks.url(forInfoKey: "AppStoreURL") else { return }
        urlOpener.open(url)
    }

    /// 로그인한 사용자를 약관 확인 또는 탭으로 보낸다.
    private func routeSignedIn(config: AppConfig) async {
        do {
            let me = try await meAPI.me()
            if let agreements = me.agreements {
                configStore.saveConfirmedAgreements(agreements)
            } else {
                configStore.clearConfirmedAgreements()
            }
            enter(me.agreements == config.agreements ? .main : .agreement)
        } catch APIError.loggedOut {
            state = .signIn
        } catch APIError.network {
            // 이미 지금 버전을 확인한 사용자만 오프라인 서재로 간다.
            enter(configStore.loadConfirmedAgreements() == config.agreements ? .main : .launchFailed)
        } catch {
            state = .launchFailed
        }
    }

    private func enter(_ next: AppState) {
        // `GET /me`를 기다리는 동안 로그아웃됐으면 덮지 않는다.
        guard tokenStore.load() != nil else {
            state = .signIn
            return
        }
        if next == .main, state != .main {
            selectedTab = .library
        }
        state = next
    }
}
