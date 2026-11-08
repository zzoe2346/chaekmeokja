import Synchronization

/// 토큰을 두는 곳. 앱은 `KeychainTokenStore`, 테스트는 `InMemoryTokenStore`를 쓴다.
public protocol TokenStore: Sendable {
    func load() -> Tokens?
    func save(_ tokens: Tokens)
    func clear()
}

/// 메모리에만 두는 저장소. 테스트와 미리 보기에 쓴다.
public final class InMemoryTokenStore: TokenStore {
    private let tokens: Mutex<Tokens?>

    public init(tokens: Tokens? = nil) {
        self.tokens = Mutex(tokens)
    }

    public func load() -> Tokens? {
        tokens.withLock { $0 }
    }

    public func save(_ tokens: Tokens) {
        self.tokens.withLock { $0 = tokens }
    }

    public func clear() {
        tokens.withLock { $0 = nil }
    }
}
