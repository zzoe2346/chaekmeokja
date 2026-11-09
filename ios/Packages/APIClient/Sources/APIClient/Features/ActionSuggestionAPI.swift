import Foundation
import HTTPTypes

/// 해보기 제안의 근거 문장 하나. 지운 문장이면 `text`가 nil일 수 있다.
public struct ActionSuggestionSource: Sendable, Equatable {
    public var highlightId: String?
    public var text: String?
    public var bookTitle: String?
    public var page: Int?

    public init(highlightId: String?, text: String?, bookTitle: String?, page: Int?) {
        self.highlightId = highlightId
        self.text = text
        self.bookTitle = bookTitle
        self.page = page
    }
}

/// 해보기 제안 하나(S10 카드).
public struct ActionSuggestion: Sendable, Equatable {
    public var suggestionId: String
    public var content: String
    public var sources: [ActionSuggestionSource]

    public init(suggestionId: String, content: String, sources: [ActionSuggestionSource]) {
        self.suggestionId = suggestionId
        self.content = content
        self.sources = sources
    }
}

/// 제안 응답의 상태. `finished`는 이미 고르기를 마친 세션.
public enum ActionSuggestionsStatus: String, Sendable, Equatable {
    case proposed
    case finished
}

/// `POST …/action-suggestions`와 `…/regenerate`의 200 본문.
public struct ActionSuggestions: Sendable, Equatable {
    public var status: ActionSuggestionsStatus
    /// `slot` 순.
    public var suggestions: [ActionSuggestion]
    public var regenerationsLeft: Int

    public init(status: ActionSuggestionsStatus, suggestions: [ActionSuggestion], regenerationsLeft: Int) {
        self.status = status
        self.suggestions = suggestions
        self.regenerationsLeft = regenerationsLeft
    }
}

/// finish로 저장할 제안 하나. `content`는 고친 문구일 때만.
public struct ActionAccept: Sendable, Equatable {
    public var suggestionId: String
    public var content: String?

    public init(suggestionId: String, content: String? = nil) {
        self.suggestionId = suggestionId
        self.content = content
    }
}

/// 저장한 해보기 하나(finish 응답, 요약의 `actions`).
public struct SessionSummaryAction: Sendable, Equatable {
    public var id: String
    public var content: String

    public init(id: String, content: String) {
        self.id = id
        self.content = content
    }
}

/// 해보기 제안(S10).
public protocol ActionSuggestionAPI: Sendable {
    /// `POST /sessions/{sessionId}/action-suggestions`.
    /// - Throws: `APIError`
    func suggestions(sessionId: String) async throws -> ActionSuggestions
    /// `POST /sessions/{sessionId}/action-suggestions/regenerate`, 본문 `{keepIds}`.
    /// - Throws: `APIError`
    func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions
    /// `POST /sessions/{sessionId}/action-suggestions/finish`, 헤더 `Idempotency-Key`, 201.
    /// - Throws: `APIError`
    func finish(sessionId: String, accept: [ActionAccept], idempotencyKey: String) async throws
        -> [SessionSummaryAction]
}

extension APIService: ActionSuggestionAPI {
    public func suggestions(sessionId: String) async throws -> ActionSuggestions {
        let body = try await sendJSON(
            SuggestionsBody.self, method: .post, path: "/sessions/\(sessionId)/action-suggestions", body: nil,
            operationID: "actionSuggestionSuggest")
        return try body.value()
    }

    public func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions {
        struct Request: Encodable {
            var keepIds: [String]
        }
        let request = try JSONEncoder().encode(Request(keepIds: keepIds))
        let body = try await sendJSON(
            SuggestionsBody.self, method: .post, path: "/sessions/\(sessionId)/action-suggestions/regenerate",
            body: request, operationID: "actionSuggestionRegenerate")
        return try body.value()
    }

    public func finish(
        sessionId: String, accept: [ActionAccept], idempotencyKey: String
    ) async throws -> [SessionSummaryAction] {
        let request = try JSONEncoder().encode(FinishRequest(accept: accept.map(FinishRequest.Item.init)))
        // 201과 `Idempotency-Key`라 원시 요청으로 보낸다(되짚어 보기 마치기와 같음).
        let (status, data) = try await rawSend(
            method: .post, path: "/sessions/\(sessionId)/action-suggestions/finish",
            headers: [HTTPField.Name("Idempotency-Key")!: idempotencyKey], body: request,
            operationID: "actionSuggestionFinish")
        guard status == 200 || status == 201 else { throw Self.error(status: status, data: data) }
        guard let body = try? RawJSON.decoder.decode(FinishBody.self, from: data) else {
            throw APIError.unexpected(status: status)
        }
        return body.actions.map { SessionSummaryAction(id: $0.id, content: $0.content) }
    }
}

/// finish 본문. `content`가 nil이면 키째 뺀다.
private struct FinishRequest: Encodable {
    struct Item: Encodable {
        var suggestionId: String
        var content: String?

        init(_ accept: ActionAccept) {
            suggestionId = accept.suggestionId
            content = accept.content
        }

        enum CodingKeys: String, CodingKey {
            case suggestionId, content
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(suggestionId, forKey: .suggestionId)
            try container.encodeIfPresent(content, forKey: .content)
        }
    }

    var accept: [Item]
}

private struct FinishBody: Decodable {
    struct Item: Decodable {
        var id: String
        var content: String
    }

    var actions: [Item]
}

private struct SuggestionsBody: Decodable, Sendable {
    struct Source: Decodable, Sendable {
        var highlightId: String?
        var text: String?
        var bookTitle: String?
        var page: Int?
    }

    struct Item: Decodable, Sendable {
        var suggestionId: String
        var content: String
        var sources: [Source]?
    }

    var status: String
    var suggestions: [Item]?
    var regenerationsLeft: Int?

    func value() throws -> ActionSuggestions {
        guard let status = ActionSuggestionsStatus(rawValue: status) else {
            throw APIError.unexpected(status: 200)
        }
        let items = (suggestions ?? []).map { item in
            ActionSuggestion(
                suggestionId: item.suggestionId, content: item.content,
                sources: (item.sources ?? []).map {
                    ActionSuggestionSource(
                        highlightId: $0.highlightId, text: $0.text, bookTitle: $0.bookTitle, page: $0.page)
                })
        }
        return ActionSuggestions(status: status, suggestions: items, regenerationsLeft: regenerationsLeft ?? 0)
    }
}
