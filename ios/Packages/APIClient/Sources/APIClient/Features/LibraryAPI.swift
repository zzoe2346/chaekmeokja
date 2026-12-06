import Foundation

/// `GET /library`에서 서재가 그리는 칸. 서버 응답을 읽고, 앱 캐시에도 같은 모양으로 쓴다.
public struct Library: Sendable, Equatable, Codable {
    public var pending: [Pending]
    public var pendingTotal: Int
    public var readingBooks: [ReadingBook]
    public var readingBookTotal: Int
    public var todayReview: TodayReview?
    public var recentHighlights: [RecentHighlight]
    public var finishedBookCount: Int
    /// 열린(`open`) 세션. 없으면 nil. 앱을 열면 이 세션의 독서 중 화면으로 간다(SES-01).
    public var openSession: OpenSession?

    public init(
        pending: [Pending],
        pendingTotal: Int,
        readingBooks: [ReadingBook],
        readingBookTotal: Int,
        todayReview: TodayReview?,
        recentHighlights: [RecentHighlight],
        finishedBookCount: Int,
        openSession: OpenSession? = nil
    ) {
        self.pending = pending
        self.pendingTotal = pendingTotal
        self.readingBooks = readingBooks
        self.readingBookTotal = readingBookTotal
        self.todayReview = todayReview
        self.recentHighlights = recentHighlights
        self.finishedBookCount = finishedBookCount
        self.openSession = openSession
    }

    /// 이어서 하기 한 줄.
    public struct Pending: Sendable, Equatable, Codable {
        public enum Kind: String, Sendable, Codable {
            case review
            case action
            /// 앱이 모르는 종류. 서재를 통째로 못 읽는 일이 없게 둔다.
            case unknown

            public init(from decoder: any Decoder) throws {
                let raw = try decoder.singleValueContainer().decode(String.self)
                self = Kind(rawValue: raw) ?? .unknown
            }
        }

        public var sessionId: String
        public var kind: Kind
        public var bookTitle: String
        public var endedAt: Date
        public var remainingPhotoCount: Int?
        public var suggestionCount: Int?

        public init(
            sessionId: String,
            kind: Kind,
            bookTitle: String,
            endedAt: Date,
            remainingPhotoCount: Int?,
            suggestionCount: Int?
        ) {
            self.sessionId = sessionId
            self.kind = kind
            self.bookTitle = bookTitle
            self.endedAt = endedAt
            self.remainingPhotoCount = remainingPhotoCount
            self.suggestionCount = suggestionCount
        }

        enum CodingKeys: String, CodingKey {
            case sessionId
            case kind = "type"
            case bookTitle
            case endedAt
            case remainingPhotoCount
            case suggestionCount
        }
    }

    /// 읽고 있는 책 카드 하나.
    public struct ReadingBook: Sendable, Equatable, Codable {
        public var id: String
        public var title: String
        public var highlightCount: Int
        /// 표지 그림 주소. 옛 서버·옛 캐시와 직접 넣은 책은 nil(색 표지).
        public var coverUrl: URL?

        public init(id: String, title: String, highlightCount: Int, coverUrl: URL? = nil) {
            self.coverUrl = coverUrl
            self.id = id
            self.title = title
            self.highlightCount = highlightCount
        }
    }

    /// 오늘의 복습 문장.
    public struct TodayReview: Sendable, Equatable, Codable {
        public var reviewId: String
        public var highlight: ReviewHighlight

        public init(reviewId: String, highlight: ReviewHighlight) {
            self.reviewId = reviewId
            self.highlight = highlight
        }
    }

    public struct ReviewHighlight: Sendable, Equatable, Codable {
        public var id: String
        public var text: String
        public var bookTitle: String
        public var page: Int?
        public var savedAt: Date

        public init(id: String, text: String, bookTitle: String, page: Int?, savedAt: Date) {
            self.id = id
            self.text = text
            self.bookTitle = bookTitle
            self.page = page
            self.savedAt = savedAt
        }
    }

    /// 최근에 남긴 문장 한 줄.
    public struct RecentHighlight: Sendable, Equatable, Codable {
        public var id: String
        public var text: String
        /// 책 제목(QA10-09). 칸을 더하기 전 서버면 nil이고, 그때는 출처 줄을 빼고 보인다.
        public var bookTitle: String?
        /// 사진 쪽수. 쪽수가 없는 사진이거나 옛 서버면 nil.
        public var page: Int?

        public init(id: String, text: String, bookTitle: String? = nil, page: Int? = nil) {
            self.id = id
            self.text = text
            self.bookTitle = bookTitle
            self.page = page
        }
    }
}

/// `GET /library`의 `openSession`.
public struct OpenSession: Sendable, Equatable, Codable {
    public var id: String
    public var bookId: String
    public var startedAt: Date
    public var photoCount: Int

    public init(id: String, bookId: String, startedAt: Date, photoCount: Int) {
        self.id = id
        self.bookId = bookId
        self.startedAt = startedAt
        self.photoCount = photoCount
    }
}

extension Library: CustomStringConvertible {
    /// 문장 본문을 담지 않는다(로그에 남지 않게).
    public var description: String {
        "Library(pending: \(pending.count), readingBooks: \(readingBooks.count), recent: \(recentHighlights.count))"
    }
}

/// 서재 받기.
public protocol LibraryAPI: Sendable {
    /// - Throws: `APIError`
    func library() async throws -> Library
}

extension APIService: LibraryAPI {
    /// `todayReview`가 생성 타입에 없어 원시 JSON으로 읽는다(`RawJSON.swift`).
    public func library() async throws -> Library {
        try await getJSON(Library.self, path: "/library", operationID: "libraryGet")
    }
}
