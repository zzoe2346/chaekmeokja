import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 인증이 필요한 호출에 `Authorization: Bearer <액세스 토큰>`을 붙이고,
/// `401 UNAUTHORIZED`면 토큰을 갱신해 같은 요청을 한 번만 다시 보낸다.
struct AuthMiddleware: ClientMiddleware {
    let tokenStore: any TokenStore
    let refresher: TokenRefresher

    func intercept(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String,
        next: @Sendable (HTTPRequest, HTTPBody?, URL) async throws -> (HTTPResponse, HTTPBody?)
    ) async throws -> (HTTPResponse, HTTPBody?) {
        if PublicOperations.ids.contains(operationID) {
            return try await next(request, body, baseURL)
        }
        guard let tokens = tokenStore.load() else {
            throw APIError.loggedOut
        }
        // 다시 보낼 때 본문을 첫 요청 그대로 쓰려고 바이트로 받아 둔다.
        let bodyData: Data? =
            if let body {
                try await Data(collecting: body, upTo: .max)
            } else {
                nil
            }

        let (response, responseBody) = try await next(
            authorized(request, with: tokens.accessToken), bodyData.map { HTTPBody($0) }, baseURL)
        guard response.status == .unauthorized else {
            return (response, responseBody)
        }
        let responseData: Data? =
            if let responseBody {
                try await Data(collecting: responseBody, upTo: .max)
            } else {
                nil
            }
        guard Self.errorCode(in: responseData) == "UNAUTHORIZED" else {
            return (response, responseData.map { HTTPBody($0) })
        }

        switch await refresher.tokens(replacing: tokens.accessToken) {
        case .failed(let error):
            throw error
        case .refreshed(let fresh):
            // 다시 보낸 요청이 또 401이어도 더 갱신하지 않는다.
            return try await next(authorized(request, with: fresh.accessToken), bodyData.map { HTTPBody($0) }, baseURL)
        }
    }

    private func authorized(_ request: HTTPRequest, with accessToken: String) -> HTTPRequest {
        var request = request
        request.headerFields[.authorization] = "Bearer \(accessToken)"
        return request
    }

    private static func errorCode(in data: Data?) -> String? {
        guard let data else { return nil }
        return (try? JSONDecoder().decode(Components.Schemas.ErrorResponse.self, from: data))?.code
    }
}
