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

    public init(
        id: String, title: String, author: String?, status: BookStatus, highlightCount: Int, actionCount: Int,
        sessionTotal: Int, sessions: [BookSession]
    ) {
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
