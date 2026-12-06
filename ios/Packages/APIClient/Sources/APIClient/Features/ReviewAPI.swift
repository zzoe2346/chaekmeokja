import Foundation
import HTTPTypes

/// 문장 범위 `[start, end]`(문장 `idx`, 양끝 포함).
public struct ReviewRange: Sendable, Equatable, Hashable, Codable {
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }
}

/// 되짚어 보기 사진 상태(서버 `PhotoStatus`).
public enum ReviewPhotoStatus: String, Sendable, Equatable {
    case registered
    case queued
    case processing
    case ready
    case lowOcr = "low_ocr"
    case failed
    /// 모르는 값.
    case unknown
}

/// 사진의 AI 추천 상태(서버 `recommendation`). 추천은 사용자가 누를 때만 고른다.
public enum ReviewRecommendation: String, Sendable, Equatable {
    /// 아직 받지 않음. "AI 추천 받기" 버튼을 보인다.
    case none
    /// 고르는 중. 다시 받는다(`pollAfterMs`).
    case pending
    /// 끝. `recommended`가 비었으면 추천할 문장을 찾지 못한 것.
    case done
    /// 받을 수 없는 사진(다 읽지 못했거나 문장이 없음).
    case unavailable
    /// 모르는 값. 버튼을 보이지 않는다.
    case unknown
}

/// 표시한 문장 묶음.
public struct ReviewMarked: Sendable, Equatable {
    public var start: Int
    public var end: Int
    public var text: String
    public var markType: String

    public init(start: Int, end: Int, text: String, markType: String) {
        self.start = start
        self.end = end
        self.text = text
        self.markType = markType
    }
}

/// 추천 문장.
public struct ReviewRecommended: Sendable, Equatable {
    public var start: Int
    public var end: Int
    public var text: String

    public init(start: Int, end: Int, text: String) {
        self.start = start
        self.end = end
        self.text = text
    }
}

/// 저장해 둔 고르기.
public struct ReviewDraft: Sendable, Equatable {
    public var selections: [ReviewRange]
    public var manualTexts: [String]
    public var skipped: Bool
    public var updatedAt: Date

    public init(selections: [ReviewRange], manualTexts: [String], skipped: Bool, updatedAt: Date) {
        self.selections = selections
        self.manualTexts = manualTexts
        self.skipped = skipped
        self.updatedAt = updatedAt
    }
}

/// 되짚어 보기 사진 한 장.
public struct ReviewPhoto: Sendable, Equatable {
    public var photoId: String
    public var shotOrder: Int
    public var status: ReviewPhotoStatus
    public var pageNumber: Int?
    public var sentenceCount: Int
    public var otherSentenceCount: Int
    public var marked: [ReviewMarked]
    public var recommended: [ReviewRecommended]
    public var draft: ReviewDraft?
    /// AI 추천 상태. `done`일 때만 `recommended`가 찬다.
    public var recommendation: ReviewRecommendation

    public init(
        photoId: String,
        shotOrder: Int,
        status: ReviewPhotoStatus,
        pageNumber: Int? = nil,
        sentenceCount: Int = 0,
        otherSentenceCount: Int = 0,
        marked: [ReviewMarked] = [],
        recommended: [ReviewRecommended] = [],
        draft: ReviewDraft? = nil,
        recommendation: ReviewRecommendation = .done
    ) {
        self.photoId = photoId
        self.shotOrder = shotOrder
        self.status = status
        self.pageNumber = pageNumber
        self.sentenceCount = sentenceCount
        self.otherSentenceCount = otherSentenceCount
        self.marked = marked
        self.recommended = recommended
        self.draft = draft
        self.recommendation = recommendation
    }
}

public struct ReviewProgress: Sendable, Equatable {
    public var ready: Int
    public var total: Int

    public init(ready: Int, total: Int) {
        self.ready = ready
        self.total = total
    }
}

/// `GET /sessions/{id}/review` 응답.
public struct SessionReview: Sendable, Equatable {
    public var sessionId: String
    public var status: String
    public var photos: [ReviewPhoto]
    public var progress: ReviewProgress
    public var pollAfterMs: Int?

    public init(
        sessionId: String, status: String, photos: [ReviewPhoto], progress: ReviewProgress, pollAfterMs: Int?
    ) {
        self.sessionId = sessionId
        self.status = status
        self.photos = photos
        self.progress = progress
        self.pollAfterMs = pollAfterMs
    }
}

public enum ReviewFetch: Sendable, Equatable {
    case fresh(SessionReview, etag: String?)
    /// 304. 받은 것 그대로.
    case notModified
}

/// 되짚어 보기 불러오기(S08).
public protocol ReviewAPI: Sendable {
    /// `GET /sessions/{id}/review`. `ifNoneMatch`가 있으면 `If-None-Match`. 304 → `.notModified`.
    /// - Throws: `APIError`
    func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch
}

extension APIService: ReviewAPI {
    public func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch {
        var headers: [HTTPField.Name: String] = [:]
        if let ifNoneMatch { headers[.ifNoneMatch] = ifNoneMatch }
        // 생성 클라이언트는 304와 ETag를 모른다(문서는 200만). 원시 요청으로 읽는다.
        let (status, fields, data) = try await rawExchange(
            method: .get, path: "/sessions/\(sessionId)/review", headers: headers, body: nil,
            operationID: "reviewReview"
        )
        if status == 304 { return .notModified }
        guard status == 200 else { throw Self.error(status: status, data: data) }
        let body: ReviewBody
        do {
            body = try RawJSON.decoder.decode(ReviewBody.self, from: data)
        } catch {
            throw APIError.unexpected(status: status)
        }
        return .fresh(body.review, etag: fields[.eTag])
    }
}

private struct ReviewBody: Decodable {
    struct Range: Decodable {
        var start: Int
        var end: Int
    }
    struct Marked: Decodable {
        var start: Int
        var end: Int
        var text: String
        var markType: String
    }
    struct Recommended: Decodable {
        var start: Int
        var end: Int
        var text: String
    }
    struct Draft: Decodable {
        var selections: [Range]
        var manualTexts: [String]
        var skipped: Bool
        var updatedAt: Date
    }
    struct Photo: Decodable {
        var photoId: String
        var shotOrder: Int
        var status: String
        var pageNumber: Int?
        var sentenceCount: Int
        var otherSentenceCount: Int
        var marked: [Marked]
        var recommended: [Recommended]
        var draft: Draft?
        /// 이 칸이 없던 서버는 추천을 분석과 함께 줬다(늘 `done`).
        var recommendation: String?
    }
    struct Progress: Decodable {
        var ready: Int
        var total: Int
    }
    var sessionId: String
    var status: String
    var photos: [Photo]
    var progress: Progress
    var pollAfterMs: Int?

    var review: SessionReview {
        SessionReview(
            sessionId: sessionId,
            status: status,
            photos: photos.map { photo in
                ReviewPhoto(
                    photoId: photo.photoId,
                    shotOrder: photo.shotOrder,
                    status: ReviewPhotoStatus(rawValue: photo.status) ?? .unknown,
                    pageNumber: photo.pageNumber,
                    sentenceCount: photo.sentenceCount,
                    otherSentenceCount: photo.otherSentenceCount,
                    marked: photo.marked.map {
                        ReviewMarked(start: $0.start, end: $0.end, text: $0.text, markType: $0.markType)
                    },
                    recommended: photo.recommended.map {
                        ReviewRecommended(start: $0.start, end: $0.end, text: $0.text)
                    },
                    draft: photo.draft.map { draft in
                        ReviewDraft(
                            selections: draft.selections.map { ReviewRange(start: $0.start, end: $0.end) },
                            manualTexts: draft.manualTexts,
                            skipped: draft.skipped,
                            updatedAt: draft.updatedAt
                        )
                    },
                    recommendation: photo.recommendation.map { ReviewRecommendation(rawValue: $0) ?? .unknown }
                        ?? .done
                )
            },
            progress: ReviewProgress(ready: progress.ready, total: progress.total),
            pollAfterMs: pollAfterMs
        )
    }
}

extension SessionReview: CustomStringConvertible {
    /// 문장 본문을 담지 않는다.
    public var description: String { "SessionReview(sessionId: \(sessionId), photos: \(photos.count))" }
}

extension ReviewMarked: CustomStringConvertible {
    public var description: String { "ReviewMarked(\(start)...\(end))" }
}

extension ReviewRecommended: CustomStringConvertible {
    public var description: String { "ReviewRecommended(\(start)...\(end))" }
}

extension ReviewDraft: CustomStringConvertible {
    /// 직접 입력 글을 담지 않는다.
    public var description: String {
        "ReviewDraft(selections: \(selections.count), manualTexts: \(manualTexts.count), skipped: \(skipped))"
    }
}

extension ReviewPhoto: CustomStringConvertible {
    public var description: String { "ReviewPhoto(photoId: \(photoId), status: \(status.rawValue))" }
}

/// 페이지 문장 한 개(S09 다른 문장).
public struct ReviewSentence: Sendable, Equatable {
    public var idx: Int
    public var text: String
    public var marked: Bool
    public var recommended: Bool

    public init(idx: Int, text: String, marked: Bool, recommended: Bool) {
        self.idx = idx
        self.text = text
        self.marked = marked
        self.recommended = recommended
    }
}

extension ReviewSentence: CustomStringConvertible {
    /// 문장 본문을 담지 않는다.
    public var description: String { "ReviewSentence(idx: \(idx))" }
}

/// 다른 문장 펼치기.
public protocol ReviewSentencesAPI: Sendable {
    /// `GET /photos/{photoId}/sentences`. `idx` 순.
    /// - Throws: `APIError`
    func sentences(photoId: String) async throws -> [ReviewSentence]
}

extension APIService: ReviewSentencesAPI {
    public func sentences(photoId: String) async throws -> [ReviewSentence] {
        let output: Operations.reviewSentences.Output
        do {
            output = try await client.reviewSentences(path: .init(photoId: photoId))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return body.sentences
                .map { ReviewSentence(idx: Int($0.idx), text: $0.text, marked: $0.marked, recommended: $0.recommended) }
                .sorted { $0.idx < $1.idx }
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

/// AI 추천 받기.
public protocol ReviewRecommendAPI: Sendable {
    /// `POST /sessions/{sessionId}/review/photos/{photoId}/recommendation`. 여러 번 불러도 서버 작업은 하나다.
    /// 결과는 되짚어 보기 조회의 `recommended`로 온다.
    /// - Returns: 지금 추천 상태(`pending`, 이미 끝났으면 `done`)
    /// - Throws: `APIError`
    func requestRecommendation(sessionId: String, photoId: String) async throws -> ReviewRecommendation
}

extension APIService: ReviewRecommendAPI {
    public func requestRecommendation(sessionId: String, photoId: String) async throws -> ReviewRecommendation {
        let output: Operations.reviewRequestRecommendation.Output
        do {
            output = try await client.reviewRequestRecommendation(
                path: .init(sessionId: sessionId, photoId: photoId))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return ReviewRecommendation(rawValue: body.recommendation) ?? .unknown
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

/// 사진을 떠날 때 저장하는 고르기. `pageNumber`는 보내지 않는다(쪽수는 PATCH로 따로).
public struct ReviewDraftRequest: Sendable, Equatable {
    public var selections: [ReviewRange]
    public var manualTexts: [String]
    public var skipped: Bool

    public init(selections: [ReviewRange], manualTexts: [String], skipped: Bool) {
        self.selections = selections
        self.manualTexts = manualTexts
        self.skipped = skipped
    }
}

extension ReviewDraftRequest: CustomStringConvertible {
    /// 직접 입력 글을 담지 않는다.
    public var description: String {
        "ReviewDraftRequest(selections: \(selections.count), manualTexts: \(manualTexts.count), skipped: \(skipped))"
    }
}

/// 마치기 뒤 갈 곳.
public enum ReviewNext: String, Sendable, Equatable {
    case action
    case summary
}

/// 마치기 응답. 갈 곳과 이번에 확정한 문장 ID(읽은 순서). 0개면 비어 있다(SEO-275).
public struct ReviewCompletion: Sendable, Equatable {
    public let next: ReviewNext
    public let highlightIds: [String]

    public init(next: ReviewNext, highlightIds: [String]) {
        self.next = next
        self.highlightIds = highlightIds
    }
}

/// 되짚어 보기 저장과 마치기.
public protocol ReviewSaveAPI: Sendable {
    /// `PUT /sessions/{sessionId}/review/photos/{photoId}`.
    /// - Throws: `APIError`
    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws
    /// `POST /sessions/{sessionId}/review/complete`, 헤더 `Idempotency-Key`.
    /// - Throws: `APIError`
    func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext
    /// `POST /sessions/{sessionId}/review/complete`. 갈 곳과 확정한 문장 ID를 함께 읽는다(SEO-275).
    /// - Throws: `APIError`
    func finishReview(sessionId: String, idempotencyKey: String) async throws -> ReviewCompletion
}

extension ReviewSaveAPI {
    /// 문장 ID를 읽지 않는 구현은 갈 곳만 돌려준다. 문장 ID가 비어 울림 장 없이 간다.
    public func finishReview(sessionId: String, idempotencyKey: String) async throws -> ReviewCompletion {
        ReviewCompletion(
            next: try await completeReview(sessionId: sessionId, idempotencyKey: idempotencyKey), highlightIds: [])
    }
}

extension APIService: ReviewSaveAPI {
    public func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {
        struct Body: Encodable {
            var selections: [ReviewRange]
            var manualTexts: [String]
            var skipped: Bool
        }
        // 생성 타입은 본문이 `JsonNode`라 원시 요청으로 보낸다.
        let body = try JSONEncoder().encode(
            Body(selections: draft.selections, manualTexts: draft.manualTexts, skipped: draft.skipped))
        try await sendNoContent(
            method: .put, path: "/sessions/\(sessionId)/review/photos/\(photoId)", body: body,
            operationID: "reviewSaveDraft")
    }

    public func completeReview(sessionId: String, idempotencyKey: String) async throws -> ReviewNext {
        try await finishReview(sessionId: sessionId, idempotencyKey: idempotencyKey).next
    }

    public func finishReview(sessionId: String, idempotencyKey: String) async throws -> ReviewCompletion {
        struct Body: Decodable {
            var next: String
            var highlightIds: [String]?
        }
        // 사진 등록과 같이 원시 요청으로 `Idempotency-Key`를 붙인다.
        let (status, data) = try await rawSend(
            method: .post, path: "/sessions/\(sessionId)/review/complete",
            headers: [HTTPField.Name("Idempotency-Key")!: idempotencyKey], body: nil,
            operationID: "reviewComplete")
        guard status == 200 else { throw Self.error(status: status, data: data) }
        guard let body = try? RawJSON.decoder.decode(Body.self, from: data) else {
            throw APIError.unexpected(status: status)
        }
        return ReviewCompletion(
            next: ReviewNext(rawValue: body.next) ?? .summary, highlightIds: body.highlightIds ?? [])
    }
}
