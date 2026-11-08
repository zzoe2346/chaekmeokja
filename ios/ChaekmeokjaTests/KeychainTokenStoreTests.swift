import APIClient
import Foundation
import Security
import Testing

@Suite
struct KeychainTokenStoreTests {
    @Test(
        "IOS-16 V16 KeychainTokenStore에 저장하면 같은 서비스 이름의 새 인스턴스가 같은 토큰을 읽고, clear() 뒤 nil, 항목 접근성은 AfterFirstUnlockThisDeviceOnly다"
    )
    func tokensPersistInKeychain() throws {
        let service = "com.chaekmeokja.tests.keychain.\(UUID().uuidString)"
        let tokens = Tokens(accessToken: "access-keychain-333", refreshToken: "refresh-keychain-333")

        let writer = KeychainTokenStore(service: service)
        defer { writer.clear() }
        writer.save(tokens)

        // 새 인스턴스(같은 서비스 이름)가 같은 토큰을 읽는다
        let reader = KeychainTokenStore(service: service)
        #expect(reader.load() == tokens)

        // 저장한 항목의 접근성 속성
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: KeychainTokenStore.account,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        #expect(status == errSecSuccess)
        let attributes = try #require(result as? [String: Any])
        let accessible = attributes[kSecAttrAccessible as String] as? String
        #expect(accessible == (kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String))

        // clear() 뒤 load()는 nil
        reader.clear()
        #expect(reader.load() == nil)
        #expect(KeychainTokenStore(service: service).load() == nil)
    }
}
