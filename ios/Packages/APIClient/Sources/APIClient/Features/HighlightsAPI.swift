import Foundation

/// 문장이 나온 책. 책이 지워졌으면 문장의 `book`이 nil이다.
public struct HighlightBookLabel: Sendable, Equatable, Codable {
    public var id: String
    public var title: String

    public init(id: String, title: String) {
        self.id = id
        self.title = title
    }
}

/// 내 문장 목록의 문장 하나.
public struct Highlight: Sendable, Equatable, Codable {
    public var id: String
    public var text: String
    public var page: Int?
    public var savedAt: Date
    public var book: HighlightBookLabel?
    /// 감상 요약(울림, 감정). 남기지 않았으면 nil.
    public var feeling: HighlightFeelingBrief?
    /// 한 줄 감상. 비었으면 nil(서버가 칸을 빼고 보낸다). 문장 탭 한 장씩 보기가 문장 아래에 보인다.
    public var feelingNote: String?

    public init(
        id: String, text: String, page: Int?, savedAt: Date, book: HighlightBookLabel?,
        feeling: HighlightFeelingBrief? = nil, feelingNote: String? = nil
    ) {
        self.id = id
        self.text = text
        self.page = page
        self.savedAt = savedAt
        self.book = book
        self.feeling = feeling
        self.feelingNote = feelingNote
    }
}

/// 목록 줄의 감상 요약. 문장 상세의 `HighlightFeeling`에서 울림과 감정만.
public struct HighlightFeelingBrief: Sendable, Equatable, Codable {
    /// 울림 1~5. 고르지 않았으면 nil.
    public var rating: Int?
    /// 고른 감정. 고른 순서.
    public var emotions: [FeelingEmotion]

    public init(rating: Int?, emotions: [FeelingEmotion]) {
        self.rating = rating
        self.emotions = emotions
    }

    private enum CodingKeys: String, CodingKey {
        case rating, emotions
    }

    /// 앱이 모르는 감정 키(서버가 나중에 더한 것)는 오류 없이 버린다.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rating = try container.decodeIfPresent(Int.self, forKey: .rating)
        emotions = try container.decode([String].self, forKey: .emotions).compactMap(FeelingEmotion.init(rawValue:))
    }
}

/// 문장 커서 한 쪽.
public struct HighlightPage: Sendable, Equatable, Codable {
    public var items: [Highlight]
    /// 마지막 쪽이면 nil. 불투명 값이라 받은 그대로 돌려준다.
    public var nextCursor: String?

    public init(items: [Highlight], nextCursor: String?) {
        self.items = items
        self.nextCursor = nextCursor
    }
}

/// 내 문장 목록(S12).
public protocol HighlightsAPI: Sendable {
    /// `GET /highlights`. nil인 값은 쿼리에 넣지 않는다. `limit`은 보내지 않는다(서버 기본).
    /// - Throws: `APIError`
    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage

    /// `GET /highlights`에 `limit`을 붙인다(책 상세의 3줄). nil이면 쿼리에 넣지 않는다.
    /// - Throws: `APIError`
    func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage
}

extension HighlightsAPI {
    /// `limit`을 다루지 않는 쪽(테스트 가짜 등)은 서버 기본 수로 받는다.
    public func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage {
        try await list(bookId: bookId, query: query, cursor: cursor)
    }
}

/// 상태를 가리지 않은 책 목록. 내 문장의 책 고르기가 쓴다.
public protocol AllBooksAPI: Sendable {
    /// `GET /books`, `status` 없이.
    /// - Throws: `APIError`
    func allBooks(cursor: String?) async throws -> BookPage
}

extension APIService: HighlightsAPI {
    public func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        try await list(bookId: bookId, query: query, cursor: cursor, limit: nil)
    }

    public func list(bookId: String?, query: String?, cursor: String?, limit: Int?) async throws -> HighlightPage {
        // 생성 코드가 `book`(`anyOf: [$ref, null]`)을 빼므로 직접 읽는다(RawJSON).
        let path = RawJSON.path(
            "/highlights",
            query: [("bookId", bookId), ("q", query), ("cursor", cursor), ("limit", limit.map(String.init))]
        )
        return try await getJSON(HighlightPage.self, path: path, operationID: "highlightList")
    }
}

extension APIService: AllBooksAPI {
    public func allBooks(cursor: String?) async throws -> BookPage {
        let output: Operations.bookList.Output
        do {
            output = try await client.bookList(query: .init(status: nil, cursor: cursor, limit: nil))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return BookPage(items: body.items.map(Book.init(response:)), nextCursor: body.nextCursor)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
