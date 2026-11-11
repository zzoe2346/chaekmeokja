import Foundation
import HTTPTypes
import OpenAPIRuntime

/// `POST /sessions/{sessionId}/photos` 본문.
public struct PhotoRegisterRequest: Sendable, Equatable {
    public var shotOrder: Int
    public var byteSize: Int
    public var blurScore: Double
    public var contentType: String
    public var pageNumber: Int?
    public var replacesPhotoId: String?
    /// 기기 OCR 결과(`clientOcr` version 1) JSON 그대로. 다시 보낼 때 같은 바이트를 보내려고 `Data`로 둔다(CAP-07). 없으면 null.
    public var clientOcr: Data?

    public init(
        shotOrder: Int,
        byteSize: Int,
        blurScore: Double,
        contentType: String = "image/jpeg",
        pageNumber: Int? = nil,
        replacesPhotoId: String? = nil,
        clientOcr: Data? = nil
    ) {
        self.shotOrder = shotOrder
        self.byteSize = byteSize
        self.blurScore = blurScore
        self.contentType = contentType
        self.pageNumber = pageNumber
        self.replacesPhotoId = replacesPhotoId
        self.clientOcr = clientOcr
    }
}

/// 등록 응답. `uploadUrl`은 서명이 든 주소라 로그에 남기지 않는다(`description`에 넣지 않음).
public struct PhotoRegistration: Sendable, Equatable {
    public var photoId: String
    public var uploadUrl: URL
    public var uploadHeaders: [String: String]
    public var expiresAt: Date

    public init(photoId: String, uploadUrl: URL, uploadHeaders: [String: String], expiresAt: Date) {
        self.photoId = photoId
        self.uploadUrl = uploadUrl
        self.uploadHeaders = uploadHeaders
        self.expiresAt = expiresAt
    }
}

extension PhotoRegistration: CustomStringConvertible {
    public var description: String { "PhotoRegistration(photoId: \(photoId))" }
}

/// 사진 등록과 완료 통보. 저장소 PUT은 앱이 백그라운드 전송으로 한다.
public protocol PhotoUploadAPI: Sendable {
    /// `POST /sessions/{sessionId}/photos`, 헤더 `Idempotency-Key`. 200·201 둘 다 성공(같은 키는 같은 사진, ADR 0010).
    /// - Throws: `APIError`
    func registerPhoto(sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest) async throws
        -> PhotoRegistration
    /// `POST /photos/{photoId}/uploaded`. 202가 성공.
    /// - Throws: `APIError`
    func markUploaded(photoId: String) async throws
}

extension APIService: PhotoUploadAPI {
    public func registerPhoto(sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest) async throws
        -> PhotoRegistration
    {
        let body = RegisterBody(
            shotOrder: request.shotOrder,
            byteSize: request.byteSize,
            blurScore: request.blurScore,
            contentType: request.contentType,
            pageNumber: request.pageNumber,
            replacesPhotoId: request.replacesPhotoId
        )
        let (status, data) = try await rawSend(
            method: .post,
            path: "/sessions/\(RawJSON.pathSegment(sessionId))/photos",
            headers: [HTTPField.Name("Idempotency-Key")!: idempotencyKey],
            body: try Self.registerBody(body, clientOcr: request.clientOcr),
            operationID: "photoRegister"
        )
        // 생성 클라이언트는 문서의 200만 안다. 서버는 새 사진에 201을 준다.
        guard status == 200 || status == 201 else { throw Self.error(status: status, data: data) }
        let response: RegisterResponse
        do {
            response = try RawJSON.decoder.decode(RegisterResponse.self, from: data)
        } catch {
            throw APIError.unexpected(status: status)
        }
        guard let url = URL(string: response.uploadUrl) else { throw APIError.unexpected(status: status) }
        return PhotoRegistration(
            photoId: response.photoId,
            uploadUrl: url,
            uploadHeaders: response.uploadHeaders,
            expiresAt: response.expiresAt
        )
    }

    /// 본문 JSON. `clientOcr`는 다시 인코딩하지 않고 받은 바이트를 그대로 붙인다(숫자 모양이 바뀌지 않게).
    /// JSON 객체가 아니면 붙이지 않는다(null).
    static func registerBody(_ body: some Encodable, clientOcr: Data?) throws -> Data {
        let encoded = try JSONEncoder().encode(body)
        guard let clientOcr, (try? JSONSerialization.jsonObject(with: clientOcr)) is [String: Any],
            encoded.last == UInt8(ascii: "}"), encoded.count > 2
        else { return encoded }
        var spliced = encoded.dropLast()
        spliced.append(contentsOf: Data(#","clientOcr":"#.utf8))
        spliced.append(clientOcr)
        spliced.append(UInt8(ascii: "}"))
        return Data(spliced)
    }

    public func markUploaded(photoId: String) async throws {
        try await sendNoContent(
            method: .post,
            path: "/photos/\(RawJSON.pathSegment(photoId))/uploaded",
            body: nil,
            operationID: "photoUploaded"
        )
    }
}

private struct RegisterBody: Encodable {
    var shotOrder: Int
    var byteSize: Int
    var blurScore: Double
    var contentType: String
    var pageNumber: Int?
    var replacesPhotoId: String?
}

private struct RegisterResponse: Decodable {
    var photoId: String
    var uploadUrl: String
    var uploadHeaders: [String: String]
    var expiresAt: Date
}
