import Foundation

/// 책 상세의 독서 세션 한 번.
public struct BookSession: Sendable, Equatable, Codable {
    public var id: String
    public var startedAt: Date
    public var endedAt: Date
    public var readSeconds: Int
    public var highlightCount: Int

    public init(id: String, startedAt: Date, endedAt: Date, readSeconds: Int, highlightCount: Int) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.readSeconds = readSeconds
        self.highlightCount = highlightCount
    }
}

/// 책 상세(S15).
public struct BookDetail: Sendable, Equatable, Codable {
    public var id: String
    public var title: String
    public var author: String?
    public var status: BookStatus
    public var highlightCount: Int
    public var actionCount: Int
    /// 이 책의 세션 전체 수. `sessions`는 최근 몇 번만 온다.
    public var sessionTotal: Int
    public var sessions: [BookSession]
    /// 표지 그림 주소. 옛 서버·옛 캐시와 직접 넣은 책은 nil(색 표지).
    public var coverUrl: URL?

    public init(
        id: String, title: String, author: String?, status: BookStatus, highlightCount: Int, actionCount: Int,
        sessionTotal: Int, sessions: [BookSession], coverUrl: URL? = nil
    ) {
        self.coverUrl = coverUrl
        self.id = id
        self.title = title
        self.author = author
        self.status = status
        self.highlightCount = highlightCount
        self.actionCount = actionCount
        self.sessionTotal = sessionTotal
        self.sessions = sessions
    }
}

/// 책 상세 보기.
public protocol BookDetailAPI: Sendable {
    /// `GET /books/{id}`.
    /// - Throws: `APIError`. 없거나 지운 책이면 404
    func bookDetail(id: String) async throws -> BookDetail
}

extension APIService: BookDetailAPI {
    public func bookDetail(id: String) async throws -> BookDetail {
        // 생성 코드가 `author`·`lastReadAt`의 null 타입을 빼므로 직접 읽는다(RawJSON).
        try await getJSON(BookDetail.self, path: "/books/\(RawJSON.pathSegment(id))", operationID: "bookDetailGet")
    }
}

/// `PATCH /books/{id}`의 `author`. 키를 빼는 것과 null을 보내는 것이 다르다.
public enum BookAuthorChange: Sendable, Equatable {
    /// 키를 보내지 않는다(그대로 둠).
    case keep
    /// `"author": null`(저자를 지움).
    case clear
    case set(String)
}

/// 책 고치기·상태 바꾸기·지우기(S15 더 보기 메뉴).
public protocol BookEditAPI: Sendable {
    /// `PATCH /books/{id}`. nil인 `title`·`status`와 `.keep`인 `author`는 본문에 넣지 않는다.
    /// - Throws: `APIError`. 409 `BOOK_DUPLICATE`, 422, 404
    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    /// `DELETE /books/{id}`. 204.
    /// - Throws: `APIError`. 409 `BOOK_HAS_OPEN_SESSION`, 404
    func deleteBook(id: String) async throws
}

extension APIService: BookEditAPI {
    public func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        var body: [String: Any] = [:]
        if let title { body["title"] = title }
        switch author {
        case .keep: break
        case .clear: body["author"] = NSNull()
        case .set(let value): body["author"] = value
        }
        if let status { body["status"] = status.rawValue }
        // 생성 코드는 `author: null`을 보내지 못해 직접 만든다(RawJSON).
        return try await sendJSON(
            BookDetail.self, method: .patch, path: "/books/\(RawJSON.pathSegment(id))",
            body: try JSONSerialization.data(withJSONObject: body), operationID: "bookDetailChange")
    }

    public func deleteBook(id: String) async throws {
        try await sendNoContent(
            method: .delete, path: "/books/\(RawJSON.pathSegment(id))", body: nil, operationID: "bookDelete")
    }
}
