import Foundation
import Security

/// 키체인에 토큰을 두는 저장소.
///
/// `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`: 잠긴 화면에서도 백그라운드 업로드가 갱신할 수 있고,
/// 백업과 새 기기로 옮겨 가지 않는다(spec Decisions).
public struct KeychainTokenStore: TokenStore {
    /// 항목 하나의 계정 이름. 토큰 둘을 JSON 하나로 묶어 둔다.
    public static let account = "tokens"

    private let service: String

    public init(service: String) {
        self.service = service
    }

    public func load() -> Tokens? {
        var query = baseQuery()
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let data = result as? Data,
            let stored = try? JSONDecoder().decode(Stored.self, from: data)
        else {
            return nil
        }
        return Tokens(accessToken: stored.accessToken, refreshToken: stored.refreshToken)
    }

    public func save(_ tokens: Tokens) {
        guard
            let data = try? JSONEncoder().encode(
                Stored(accessToken: tokens.accessToken, refreshToken: tokens.refreshToken))
        else {
            return
        }
        let update: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(baseQuery() as CFDictionary, update as CFDictionary)
        if status == errSecItemNotFound {
            var add = baseQuery()
            add.merge(update) { _, new in new }
            SecItemAdd(add as CFDictionary, nil)
        }
    }

    public func clear() {
        SecItemDelete(baseQuery() as CFDictionary)
    }

    private func baseQuery() -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: Self.account,
        ]
    }

    private struct Stored: Codable {
        var accessToken: String
        var refreshToken: String
    }
}
