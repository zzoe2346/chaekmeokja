import Foundation

/// 해보기 상태. 와이어 값은 `todo`, `done`.
public enum ActionStatus: String, Sendable, Equatable, Hashable, Codable {
    case todo
    case done
}

/// 해보기가 나온 문장 하나. 문장을 지웠으면 `deleted`이고 `text`·`highlightId`가 nil이다.
public struct ActionSource: Sendable, Equatable, Codable {
    public var highlightId: String?
    public var text: String?
    public var page: Int?
    public var bookTitle: String
    public var deleted: Bool

    public init(highlightId: String?, text: String?, page: Int?, bookTitle: String, deleted: Bool) {
        self.highlightId = highlightId
        self.text = text
        self.page = page
        self.bookTitle = bookTitle
        self.deleted = deleted
    }
}

/// 저장한 해보기 하나.
public struct Action: Sendable, Equatable, Codable {
    public var id: String
    public var content: String
    public var status: ActionStatus
    public var savedAt: Date
    public var doneAt: Date?
    public var sources: [ActionSource]

    public init(
        id: String, content: String, status: ActionStatus, savedAt: Date, doneAt: Date?, sources: [ActionSource]
    ) {
        self.id = id
        self.content = content
        self.status = status
        self.savedAt = savedAt
        self.doneAt = doneAt
        self.sources = sources
    }
}

/// 상태별 해보기 수.
public struct ActionCounts: Sendable, Equatable, Codable {
    public var todo: Int
    public var done: Int

    public init(todo: Int, done: Int) {
        self.todo = todo
        self.done = done
    }
}

/// 해보기 커서 한 쪽.
public struct ActionPage: Sendable, Equatable, Codable {
    public var items: [Action]
    /// 마지막 쪽이면 nil. 불투명 값이라 받은 그대로 돌려준다.
    public var nextCursor: String?
    public var counts: ActionCounts

    public init(items: [Action], nextCursor: String?, counts: ActionCounts) {
        self.items = items
        self.nextCursor = nextCursor
        self.counts = counts
    }
}

/// 내 해보기(S14, S18).
public protocol ActionsAPI: Sendable {
    /// `GET /actions`. nil인 `bookId`·`cursor`는 쿼리에 넣지 않는다.
    /// - Throws: `APIError`
    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage

    /// `GET /actions/{id}`.
    /// - Throws: `APIError`. 없거나 지운 해보기면 404
    func actionDetail(id: String) async throws -> Action

    /// `PATCH /actions/{id}`. nil인 값은 본문에 넣지 않는다.
    /// - Throws: `APIError`. 문구가 규칙에 맞지 않으면 422
    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action

    /// `DELETE /actions/{id}`. 204면 끝난다.
    /// - Throws: `APIError`. 없거나 이미 지운 해보기면 404
    func deleteAction(id: String) async throws

    /// `POST /actions/{id}/restore`. 지운 해보기를 되살린다.
    /// - Throws: `APIError`. 되살리는 시간이 지났으면 410 `RESTORE_EXPIRED`
    func restoreAction(id: String) async throws -> Action
}

extension APIService: ActionsAPI {
    public func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        // 생성 코드는 `nextCursor`·`doneAt`의 null 타입을 읽지만, 출처의 null 값까지 한 모양으로 읽으려고 직접 받는다.
        let path = RawJSON.path(
            "/actions",
            query: [("status", status.rawValue), ("bookId", bookId), ("cursor", cursor), ("limit", String(limit))]
        )
        return try await getJSON(ActionPage.self, path: path, operationID: "actionList")
    }

    public func actionDetail(id: String) async throws -> Action {
        try await getJSON(Action.self, path: "/actions/\(RawJSON.pathSegment(id))", operationID: "actionDetail")
    }

    public func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        var body: [String: String] = [:]
        if let content { body["content"] = content }
        if let status { body["status"] = status.rawValue }
        return try await sendJSON(
            Action.self, method: .patch, path: "/actions/\(RawJSON.pathSegment(id))",
            body: try JSONEncoder().encode(body), operationID: "actionChange"
        )
    }

    public func deleteAction(id: String) async throws {
        try await sendNoContent(
            method: .delete, path: "/actions/\(RawJSON.pathSegment(id))", body: nil, operationID: "actionDelete")
    }

    public func restoreAction(id: String) async throws -> Action {
        try await sendJSON(
            Action.self, method: .post, path: "/actions/\(RawJSON.pathSegment(id))/restore", body: nil,
            operationID: "actionRestore")
    }
}
