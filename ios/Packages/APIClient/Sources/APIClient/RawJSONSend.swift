import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 생성 코드가 다루지 못하는 요청(`JsonNode` 본문, `anyOf` 응답)을 직접 보낸다.
///
/// `getJSON`과 같은 인증 미들웨어와 전송을 탄다.
extension APIService {
    /// 본문을 JSON으로 보내고 200 응답을 `T`로 읽는다.
    func sendJSON<T: Decodable & Sendable>(
        _ type: T.Type, method: HTTPRequest.Method, path: String, body: Data?, operationID: String
    ) async throws -> T {
        let (status, data) = try await rawSend(method: method, path: path, body: body, operationID: operationID)
        guard status == 200 else { throw Self.error(status: status, data: data) }
        do {
            return try RawJSON.decoder.decode(T.self, from: data)
        } catch {
            throw APIError.unexpected(status: status)
        }
    }

    /// 보내고 2xx면 본문 없이 끝낸다.
    func sendNoContent(method: HTTPRequest.Method, path: String, body: Data?, operationID: String) async throws {
        let (status, data) = try await rawSend(method: method, path: path, body: body, operationID: operationID)
        guard (200..<300).contains(status) else { throw Self.error(status: status, data: data) }
    }

    /// 상태와 본문을 그대로 돌려준다. 문서에 없는 성공 상태(사진 등록 201)를 읽을 때 쓴다.
    func rawSend(
        method: HTTPRequest.Method, path: String, headers: [HTTPField.Name: String] = [:], body: Data?,
        operationID: String
    ) async throws -> (Int, Data) {
        let (status, _, data) = try await rawExchange(
            method: method, path: path, headers: headers, body: body, operationID: operationID)
        return (status, data)
    }

    /// `rawSend`에 응답 헤더를 더한다(되짚어 보기 `ETag`).
    func rawExchange(
        method: HTTPRequest.Method, path: String, headers: [HTTPField.Name: String] = [:], body: Data?,
        operationID: String
    ) async throws -> (Int, HTTPFields, Data) {
        var fields: HTTPFields = [.accept: "application/json"]
        if body != nil {
            fields[.contentType] = "application/json"
        }
        for (name, value) in headers {
            fields[name] = value
        }
        let request = HTTPRequest(method: method, scheme: nil, authority: nil, path: path, headerFields: fields)
        let requestBody = body.map { HTTPBody($0) }
        do {
            let (head, responseBody) = try await authMiddleware.intercept(
                request, body: requestBody, baseURL: baseURL, operationID: operationID,
                next: { [transport] request, body, baseURL in
                    try await transport.send(request, body: body, baseURL: baseURL, operationID: operationID)
                }
            )
            let data = if let responseBody { try await Data(collecting: responseBody, upTo: .max) } else { Data() }
            return (head.status.code, head.headerFields, data)
        } catch {
            throw APIError.from(error)
        }
    }

    static func error(status: Int, data: Data) -> APIError {
        guard let body = try? JSONDecoder().decode(Components.Schemas.ErrorResponse.self, from: data) else {
            return APIError.unexpected(status: status)
        }
        return APIError.from(statusCode: status, body: body)
    }
}
