import Foundation

/// 문장에서 나온 해보기 하나.
public struct HighlightAction: Sendable, Equatable, Codable {
    public var id: String
    public var content: String
    /// `todo`, `done` 등 서버 값 그대로.
    public var status: String

    public init(id: String, content: String, status: String) {
        self.id = id
        self.content = content
        self.status = status
    }

    public var isDone: Bool { status == "done" }
}

/// 문장 상세(S13, S16).
public struct HighlightDetail: Sendable, Equatable, Codable {
    public var id: String
    public var text: String
    public var page: Int?
    public var savedAt: Date
    public var book: HighlightBookLabel?
    public var photoId: String?
    public var actions: [HighlightAction]

    public init(
        id: String, text: String, page: Int?, savedAt: Date, book: HighlightBookLabel?, photoId: String?,
        actions: [HighlightAction]
    ) {
        self.id = id
        self.text = text
        self.page = page
        self.savedAt = savedAt
        self.book = book
        self.photoId = photoId
        self.actions = actions
    }
}

/// 연관 있는 문장 하나.
public struct SimilarHighlight: Sendable, Equatable, Codable {
    public var id: String
    public var text: String
    public var bookId: String?
    public var bookTitle: String?
    public var page: Int?

    public init(id: String, text: String, bookId: String?, bookTitle: String?, page: Int?) {
        self.id = id
        self.text = text
        self.bookId = bookId
        self.bookTitle = bookTitle
        self.page = page
    }
}

/// 문장 고치기 방법(`editMethod`).
public enum HighlightEditMethod: String, Sendable {
    case manual
    case ai
}

/// AI로 고치기 제안.
public struct AICorrection: Sendable, Equatable {
    public var changed: Bool
    public var suggestedText: String

    public init(changed: Bool, suggestedText: String) {
        self.changed = changed
        self.suggestedText = suggestedText
    }
}

/// 원본 사진의 서명 주소. 그림을 받을 때만 쓰고 두지 않는다.
public struct PhotoImageURL: Sendable, Equatable {
    public var url: URL
    public var expiresAt: Date

    public init(url: URL, expiresAt: Date) {
        self.url = url
        self.expiresAt = expiresAt
    }
}

/// 문장 상세 읽기.
public protocol HighlightDetailAPI: Sendable {
    /// `GET /highlights/{id}`
    func detail(id: String) async throws -> HighlightDetail
    /// `GET /highlights/{id}/similar`의 `items`
    func similar(id: String) async throws -> [SimilarHighlight]
}

/// 문장 고치기와 지우기.
public protocol HighlightEditAPI: Sendable {
    /// `PATCH /highlights/{id} { editedText, editMethod }`
    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail
    /// `POST /highlights/{id}/ai-correction`
    func aiCorrection(id: String) async throws -> AICorrection
    /// `DELETE /highlights/{id}`(204)
    func delete(id: String) async throws
}

/// 원본 사진과 쪽수.
public protocol PhotosAPI: Sendable {
    /// `GET /photos/{photoId}/image`
    func imageURL(photoId: String) async throws -> PhotoImageURL
    /// `PATCH /photos/{photoId} { pageNumber }`. nil이면 `"pageNumber": null`. 응답의 `pageNumber`를 돌려준다.
    func changePageNumber(photoId: String, page: Int?) async throws -> Int?
}

/// 기기 등록.
public protocol DevicesAPI: Sendable {
    /// `PUT /me/devices/{deviceId} { platform: "ios", pushToken, appVersion }`(204)
    func register(deviceId: String, pushToken: String, appVersion: String) async throws
}
extension APIService: HighlightDetailAPI {
    public func detail(id: String) async throws -> HighlightDetail {
        // 생성 코드가 `book`(`anyOf: [$ref, null]`)을 빼므로 직접 읽는다.
        try await getJSON(
            HighlightDetail.self, path: "/highlights/\(RawJSON.pathSegment(id))", operationID: "highlightDetail")
    }

    public func similar(id: String) async throws -> [SimilarHighlight] {
        struct Body: Decodable, Sendable { var items: [SimilarHighlight] }
        return try await getJSON(
            Body.self, path: "/highlights/\(RawJSON.pathSegment(id))/similar", operationID: "highlightSimilar"
        ).items
    }
}

extension APIService: HighlightEditAPI {
    public func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        struct Body: Encodable {
            var editedText: String
            var editMethod: String
        }
        let body = try JSONEncoder().encode(Body(editedText: text, editMethod: method.rawValue))
        return try await sendJSON(
            HighlightDetail.self, method: .patch, path: "/highlights/\(RawJSON.pathSegment(id))", body: body,
            operationID: "highlightEdit")
    }

    public func aiCorrection(id: String) async throws -> AICorrection {
        struct Body: Decodable, Sendable {
            var changed: Bool
            var suggestedText: String
        }
        let body = try await sendJSON(
            Body.self, method: .post, path: "/highlights/\(RawJSON.pathSegment(id))/ai-correction", body: nil,
            operationID: "highlightAiCorrection")
        return AICorrection(changed: body.changed, suggestedText: body.suggestedText)
    }

    public func delete(id: String) async throws {
        try await sendNoContent(
            method: .delete, path: "/highlights/\(RawJSON.pathSegment(id))", body: nil, operationID: "highlightDelete")
    }
}

extension APIService: PhotosAPI {
    public func imageURL(photoId: String) async throws -> PhotoImageURL {
        struct Body: Decodable, Sendable {
            var url: URL
            var expiresAt: Date
        }
        let body = try await getJSON(
            Body.self, path: "/photos/\(RawJSON.pathSegment(photoId))/image", operationID: "photoImage")
        return PhotoImageURL(url: body.url, expiresAt: body.expiresAt)
    }

    public func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        // `pageNumber: null`(쪽수 지우기)이 빠지지 않게 직접 쓴다.
        let body = Data(#"{"pageNumber":\#(page.map(String.init) ?? "null")}"#.utf8)
        struct Response: Decodable, Sendable { var pageNumber: Int? }
        return try await sendJSON(
            Response.self, method: .patch, path: "/photos/\(RawJSON.pathSegment(photoId))", body: body,
            operationID: "photoChangePageNumber"
        ).pageNumber
    }
}

extension APIService: DevicesAPI {
    public func register(deviceId: String, pushToken: String, appVersion: String) async throws {
        struct Body: Encodable {
            var platform: String
            var pushToken: String
            var appVersion: String
        }
        let body = try JSONEncoder().encode(Body(platform: "ios", pushToken: pushToken, appVersion: appVersion))
        try await sendNoContent(
            method: .put, path: "/me/devices/\(RawJSON.pathSegment(deviceId))", body: body,
            operationID: "deviceRegister")
    }
}
