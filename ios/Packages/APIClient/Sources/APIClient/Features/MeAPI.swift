/// 복습 알림 설정(`GET /me`, `PATCH /me/settings`의 `settings`).
public struct UserSettings: Sendable, Equatable {
    public var reviewEnabled: Bool
    /// 알림 시각 `"HH:mm"`(24시간).
    public var reviewTime: String
    public var hidePreview: Bool

    public init(reviewEnabled: Bool = false, reviewTime: String = "21:00", hidePreview: Bool = false) {
        self.reviewEnabled = reviewEnabled
        self.reviewTime = reviewTime
        self.hidePreview = hidePreview
    }
}

/// `GET /me`에서 앱이 쓰는 값.
public struct Me: Sendable, Equatable {
    /// 사용자 ID. 사용자별 캐시 이름에 쓴다.
    public var id: String
    /// 사용자가 확인한 약관 버전. 아직 확인하지 않았으면 nil.
    public var agreements: Agreements?
    /// 로그인 공급자(`apple`).
    public var providers: [String]
    /// 가린 이메일. 공급자가 이메일을 주지 않았으면 nil. 로그에 남기지 않는다.
    public var emailMasked: String?
    public var settings: UserSettings

    public init(
        id: String,
        agreements: Agreements?,
        providers: [String] = ["apple"],
        emailMasked: String? = nil,
        settings: UserSettings = UserSettings()
    ) {
        self.id = id
        self.agreements = agreements
        self.providers = providers
        self.emailMasked = emailMasked
        self.settings = settings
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
                Agreements(
                    termsVersion: $0.termsVersion,
                    privacyVersion: $0.privacyVersion,
                    aiProcessingVersion: $0.aiProcessingVersion
                )
            },
            providers: body.providers ?? [],
            emailMasked: body.emailMasked,
            settings: body.settings.map(\.userSettings) ?? UserSettings()
        )
    }
}

/// `GET /me` 본문에서 읽는 칸. `agreements`는 생성 타입에 없다(`RawJSON.swift`).
private struct MeBody: Decodable, Sendable {
    struct AgreementsBody: Decodable, Sendable {
        let termsVersion: String
        let privacyVersion: String
        /// 이 칸 전에 남긴 기록이면 null(AUTH-05)
        let aiProcessingVersion: String?
    }

    let id: String
    let agreements: AgreementsBody?
    let providers: [String]?
    let emailMasked: String?
    let settings: SettingsBody?
}

/// `settings` 칸. `PATCH /me/settings` 응답도 같은 꼴이다.
struct SettingsBody: Decodable, Sendable {
    let reviewEnabled: Bool
    /// 서버가 아직 시각을 정하지 않았으면 null. 그때는 기본 "21:00"으로 본다.
    let reviewTime: String?
    let hidePreview: Bool

    var userSettings: UserSettings {
        UserSettings(reviewEnabled: reviewEnabled, reviewTime: reviewTime ?? "21:00", hidePreview: hidePreview)
    }
}
