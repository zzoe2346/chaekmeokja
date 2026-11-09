import Foundation

/// 계정 삭제 사유(SET-05). `text`는 `other`일 때만 둔다.
///
/// 설명(`description`)에는 사유 글을 넣지 않는다. 로그나 오류 설명으로 새지 않게. (위험: 데이터노출)
public struct DeletionReason: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible {
    /// `not_using`, `missing_feature`, `privacy`, `hard_to_use`, `other`
    public var code: String
    public var text: String?

    public init(code: String, text: String? = nil) {
        self.code = code
        self.text = text
    }

    public var description: String {
        "DeletionReason(code: \(code), text: \(text == nil ? "nil" : "<숨김>"))"
    }

    public var debugDescription: String { description }
}

/// 계정 삭제(SET-05).
public protocol AccountDeleteAPI: Sendable {
    /// `DELETE /me`(202). 본문 `{ "confirm": "DELETE", "reason"? }`. `reason`이 nil이면 키가 없다.
    /// - Throws: `APIError`. 지운 계정에 다시 보내면 갱신이 실패해 `.loggedOut`.
    func deleteAccount(reason: DeletionReason?) async throws

    /// 서버를 부르지 않고 저장한 토큰을 지운다. 지운 계정의 리프레시 토큰으로 `POST /auth/logout`을 보내지 않으려고.
    func discardTokens()
}

extension APIService: AccountDeleteAPI {
    public func deleteAccount(reason: DeletionReason?) async throws {
        let body: Data
        do {
            body = try JSONEncoder().encode(DeleteAccountBody(reason: reason))
        } catch {
            throw APIError.unexpected(status: 0)
        }
        try await sendNoContent(method: .delete, path: "/me", body: body, operationID: "meDelete")
    }

    public func discardTokens() {
        tokenStore.clear()
    }
}

/// nil 칸은 키째 빼고 쓴다.
private struct DeleteAccountBody: Encodable {
    let reason: DeletionReason?

    enum CodingKeys: String, CodingKey {
        case confirm, reason
    }

    enum ReasonKeys: String, CodingKey {
        case code, text
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode("DELETE", forKey: .confirm)
        if let reason {
            var nested = container.nestedContainer(keyedBy: ReasonKeys.self, forKey: .reason)
            try nested.encode(reason.code, forKey: .code)
            try nested.encodeIfPresent(reason.text, forKey: .text)
        }
    }
}
