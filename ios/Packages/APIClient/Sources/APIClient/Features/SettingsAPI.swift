import Foundation

/// `PATCH /me/settings`로 바꿀 칸. nil인 칸은 본문에 넣지 않는다.
public struct SettingsChange: Sendable, Equatable {
    public var reviewEnabled: Bool?
    /// `"HH:mm"`(24시간).
    public var reviewTime: String?
    public var hidePreview: Bool?
    /// 기기 시간대(`Asia/Seoul`). 알림 켜기와 시간 바꾸기에만 보낸다.
    public var timeZone: String?
    /// 처음 문장 세션의 알림 묻기를 마쳤다(S11, ACT-06).
    public var notificationAsked: Bool?

    public init(
        reviewEnabled: Bool? = nil, reviewTime: String? = nil, hidePreview: Bool? = nil, timeZone: String? = nil,
        notificationAsked: Bool? = nil
    ) {
        self.reviewEnabled = reviewEnabled
        self.reviewTime = reviewTime
        self.hidePreview = hidePreview
        self.timeZone = timeZone
        self.notificationAsked = notificationAsked
    }
}

/// 복습 알림 설정 바꾸기.
public protocol SettingsAPI: Sendable {
    /// `PATCH /me/settings`. 본문에는 nil이 아닌 칸만 넣는다. 200 응답의 `settings`를 돌려준다.
    /// - Throws: `APIError`
    func updateSettings(_ change: SettingsChange) async throws -> UserSettings
}

extension APIService: SettingsAPI {
    public func updateSettings(_ change: SettingsChange) async throws -> UserSettings {
        let body: Data
        do {
            body = try JSONEncoder().encode(SettingsChangeBody(change))
        } catch {
            throw APIError.unexpected(status: 0)
        }
        // 요청 본문이 생성 타입에서 `JsonNode`라 직접 보낸다.
        let response = try await sendJSON(
            SettingsResponseBody.self, method: .patch, path: "/me/settings", body: body,
            operationID: "meChangeSettings")
        return response.settings.userSettings
    }
}

/// nil 칸은 키째 빼고 쓴다(`encodeIfPresent`).
private struct SettingsChangeBody: Encodable {
    let change: SettingsChange

    init(_ change: SettingsChange) {
        self.change = change
    }

    enum CodingKeys: String, CodingKey {
        case reviewEnabled, reviewTime, hidePreview, timeZone, notificationAsked
    }

    func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(change.reviewEnabled, forKey: .reviewEnabled)
        try container.encodeIfPresent(change.reviewTime, forKey: .reviewTime)
        try container.encodeIfPresent(change.hidePreview, forKey: .hidePreview)
        try container.encodeIfPresent(change.timeZone, forKey: .timeZone)
        try container.encodeIfPresent(change.notificationAsked, forKey: .notificationAsked)
    }
}

/// 200 본문(`MeResponse`) 중 `settings`.
private struct SettingsResponseBody: Decodable, Sendable {
    let settings: SettingsBody
}
