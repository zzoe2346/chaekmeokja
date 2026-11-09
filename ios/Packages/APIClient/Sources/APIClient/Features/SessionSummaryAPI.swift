import Foundation

/// 독서 완료 요약(S11). `GET /sessions/{sessionId}/summary` 200 본문.
public struct SessionSummary: Sendable, Equatable {
    public var readSeconds: Int
    public var photoCount: Int
    public var savedCount: Int
    /// 저장한 해보기, `slot` 순.
    public var actions: [SessionSummaryAction]
    /// 처음 문장을 남긴 세션이고 아직 묻지 않았으면 true(ACT-06).
    public var askNotification: Bool

    public init(
        readSeconds: Int, photoCount: Int, savedCount: Int, actions: [SessionSummaryAction], askNotification: Bool
    ) {
        self.readSeconds = readSeconds
        self.photoCount = photoCount
        self.savedCount = savedCount
        self.actions = actions
        self.askNotification = askNotification
    }
}

/// 세션 요약.
public protocol SessionSummaryAPI: Sendable {
    /// `GET /sessions/{sessionId}/summary`.
    /// - Throws: `APIError`. 남의 세션·없는 세션은 404
    func summary(sessionId: String) async throws -> SessionSummary
}

extension APIService: SessionSummaryAPI {
    public func summary(sessionId: String) async throws -> SessionSummary {
        struct Body: Decodable, Sendable {
            struct Item: Decodable, Sendable {
                var id: String
                var content: String
            }

            var readSeconds: Int
            var photoCount: Int
            var savedCount: Int
            var actions: [Item]?
            var askNotification: Bool?
        }
        let body = try await getJSON(
            Body.self, path: "/sessions/\(sessionId)/summary", operationID: "actionSuggestionSummary")
        return SessionSummary(
            readSeconds: body.readSeconds, photoCount: body.photoCount, savedCount: body.savedCount,
            actions: (body.actions ?? []).map { SessionSummaryAction(id: $0.id, content: $0.content) },
            askNotification: body.askNotification ?? false)
    }
}
