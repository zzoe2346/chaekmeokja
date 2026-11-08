import APIClient
import Foundation

/// 받은 `/app-config`와 사용자가 확인한 약관 버전을 기기에 둔다. 비밀 값이 없어 `UserDefaults`에 JSON으로 둔다.
struct AppConfigStore {
    private static let configKey = "appConfig"
    private static let confirmedAgreementsKey = "confirmedAgreements"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    func saveConfig(_ config: AppConfig) {
        save(config, forKey: Self.configKey)
    }

    func loadConfig() -> AppConfig? {
        load(AppConfig.self, forKey: Self.configKey)
    }

    /// `GET /me`가 준 사용자의 약관 버전. 연결이 없을 때 이미 확인한 사용자인지 보는 데 쓴다.
    func saveConfirmedAgreements(_ agreements: Agreements) {
        save(agreements, forKey: Self.confirmedAgreementsKey)
    }

    func loadConfirmedAgreements() -> Agreements? {
        load(Agreements.self, forKey: Self.confirmedAgreementsKey)
    }

    func clearConfirmedAgreements() {
        defaults.removeObject(forKey: Self.confirmedAgreementsKey)
    }

    private func save(_ value: some Encodable, forKey key: String) {
        guard let data = try? JSONEncoder().encode(value) else { return }
        defaults.set(data, forKey: key)
    }

    private func load<T: Decodable>(_ type: T.Type, forKey key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }
}
