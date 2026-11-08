import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 생성 코드가 읽지 못하는 응답을 직접 읽는다.
///
/// `swift-openapi-generator`는 `anyOf: [$ref, null]` 속성(`MeResponse.agreements`, `LibraryResponse.todayReview`)을
/// 타입에서 빼 버린다. 그 응답만 같은 인증 미들웨어와 전송으로 받아 `JSONDecoder`로 읽는다.
extension APIService {
    func getJSON<T: Decodable & Sendable>(_ type: T.Type, path: String, operationID: String) async throws -> T {
        let request = HTTPRequest(
            method: .get, scheme: nil, authority: nil, path: path,
            headerFields: [.accept: "application/json"]
        )
        let response: HTTPResponse
        let data: Data
        do {
            let (head, body) = try await authMiddleware.intercept(
                request, body: nil, baseURL: baseURL, operationID: operationID,
                next: { [transport] request, body, baseURL in
                    try await transport.send(request, body: body, baseURL: baseURL, operationID: operationID)
                }
            )
            response = head
            data = if let body { try await Data(collecting: body, upTo: .max) } else { Data() }
        } catch {
            throw APIError.from(error)
        }
        let status = response.status.code
        guard status == 200 else {
            guard let body = try? JSONDecoder().decode(Components.Schemas.ErrorResponse.self, from: data) else {
                throw APIError.unexpected(status: status)
            }
            throw APIError.from(statusCode: status, body: body)
        }
        do {
            return try RawJSON.decoder.decode(T.self, from: data)
        } catch {
            throw APIError.unexpected(status: status)
        }
    }
}

enum RawJSON {
    /// 서버 시각(ISO 8601, 소수 초가 있거나 없음)을 읽는다.
    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let fractional = ISO8601DateFormatter()
            fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text) {
                return date
            }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "날짜가 아니다"))
        }
        return decoder
    }()
}
extension RawJSON {
    /// 쿼리 값이 nil이면 빼고 경로에 붙인다. 값은 퍼센트 인코딩한다(`&`, `+`, `=`, 한글 포함).
    static func path(_ path: String, query: [(String, String?)]) -> String {
        let items = query.compactMap { name, value -> String? in
            guard let value else { return nil }
            return "\(name)=\(encode(value))"
        }
        guard !items.isEmpty else { return path }
        return path + "?" + items.joined(separator: "&")
    }

    /// 경로 한 마디(`/highlights/{id}`의 id). `/`·`?`·`#`도 인코딩한다.
    static func pathSegment(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }

    private static let queryValueAllowed: CharacterSet = {
        var allowed = CharacterSet.urlQueryAllowed
        allowed.remove(charactersIn: "&+=?#")
        return allowed
    }()

    private static func encode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: queryValueAllowed) ?? value
    }
}
