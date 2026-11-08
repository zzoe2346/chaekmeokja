import APIClient
import AuthenticationServices
import CryptoKit
import Foundation
import Security

/// Apple 로그인 창이 준 값.
struct AppleAuthorization: Sendable {
    let identityToken: String
    let authorizationCode: String
}

extension AppleAuthorization: CustomStringConvertible {
    /// 토큰을 담지 않는다.
    var description: String { "AppleAuthorization(…)" }
}

/// Apple 로그인 창. 앱은 `SystemAppleAuthorizer`, 테스트는 가짜를 쓴다.
protocol AppleAuthorizing: Sendable {
    /// `nonceHash`를 Apple 요청의 nonce로 넣고 창을 띄운다.
    ///
    /// - Throws: 취소면 `ASAuthorizationError(.canceled)`
    func authorize(nonceHash: String) async throws -> AppleAuthorization
}

/// 시도마다 nonce를 만들고 Apple 창을 거쳐 서버로 보낼 값을 만든다.
///
/// 원래 nonce는 그 시도의 메모리에만 있다. Apple에는 SHA-256 16진수를 넣는다(서버 `AppleTokenVerifier` 규칙).
struct AppleSignIn: Sendable {
    let authorizer: any AppleAuthorizing

    func credential() async throws -> AppleCredential {
        let nonce = try Self.makeNonce()
        let authorization = try await authorizer.authorize(nonceHash: Self.sha256Hex(nonce))
        return AppleCredential(
            identityToken: authorization.identityToken,
            authorizationCode: authorization.authorizationCode,
            nonce: nonce
        )
    }

    /// 32바이트 난수의 16진수.
    static func makeNonce() throws -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        let status = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        guard status == errSecSuccess else {
            throw AppleSignInError.randomUnavailable
        }
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    static func sha256Hex(_ value: String) -> String {
        SHA256.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}

enum AppleSignInError: Error {
    case randomUnavailable
    case missingCredential
}

/// `ASAuthorizationController`로 실제 Apple 창을 띄운다.
struct SystemAppleAuthorizer: AppleAuthorizing {
    func authorize(nonceHash: String) async throws -> AppleAuthorization {
        try await AppleAuthorizationSession().run(nonceHash: nonceHash)
    }
}

/// Apple 창 한 번. 대리자 콜백을 `async`로 바꾼다.
@MainActor
private final class AppleAuthorizationSession: NSObject, ASAuthorizationControllerDelegate {
    private var continuation: CheckedContinuation<AppleAuthorization, any Error>?
    /// 콜백이 올 때까지 잡아 둔다(대리자는 약한 참조라 놓치면 콜백이 오지 않는다).
    private var controller: ASAuthorizationController?

    func run(nonceHash: String) async throws -> AppleAuthorization {
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email]
        request.nonce = nonceHash
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = self
        self.controller = controller
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            controller.performRequests()
        }
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithAuthorization authorization: ASAuthorization
    ) {
        let credential = authorization.credential as? ASAuthorizationAppleIDCredential
        let token = credential?.identityToken.flatMap { String(data: $0, encoding: .utf8) }
        let code = credential?.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
        MainActor.assumeIsolated {
            if let token, let code {
                finish(.success(AppleAuthorization(identityToken: token, authorizationCode: code)))
            } else {
                finish(.failure(AppleSignInError.missingCredential))
            }
        }
    }

    nonisolated func authorizationController(
        controller: ASAuthorizationController,
        didCompleteWithError error: any Error
    ) {
        MainActor.assumeIsolated {
            finish(.failure(error))
        }
    }

    private func finish(_ result: Result<AppleAuthorization, any Error>) {
        continuation?.resume(with: result)
        continuation = nil
        controller = nil
    }
}
