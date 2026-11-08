/// `GET /me`에서 앱이 쓰는 값.
public struct Me: Sendable, Equatable {
    /// 사용자 ID. 사용자별 캐시 이름에 쓴다.
    public var id: String
    /// 사용자가 확인한 약관 버전. 아직 확인하지 않았으면 nil.
    public var agreements: Agreements?

    public init(id: String, agreements: Agreements?) {
        self.id = id
        self.agreements = agreements
    }

    public init(agreements: Agreements?) {
        self.init(id: "", agreements: agreements)
    }
}

/// 내 정보.
public protocol MeAPI: Sendable {
    /// - Throws: `APIError`. 저장한 토큰이 없거나 갱신이 거절되면 `.loggedOut`
    func me() async throws -> Me
}

extension APIService: MeAPI {
    public func me() async throws -> Me {
        let body = try await getJSON(MeBody.self, path: "/me", operationID: "meMe")
        return Me(
            id: body.id,
            agreements: body.agreements.map {
                Agreements(termsVersion: $0.termsVersion, privacyVersion: $0.privacyVersion)
            }
        )
    }
}

/// `GET /me` 본문에서 읽는 칸. `agreements`는 생성 타입에 없다(`RawJSON.swift`).
private struct MeBody: Decodable, Sendable {
    struct AgreementsBody: Decodable, Sendable {
        let termsVersion: String
        let privacyVersion: String
    }

    let id: String
    let agreements: AgreementsBody?
}
