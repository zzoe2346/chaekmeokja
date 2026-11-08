import Foundation
import HTTPTypes
import OpenAPIRuntime

/// 인증이 필요한 호출에 `Authorization: Bearer <액세스 토큰>`을 붙인다.
struct AuthMiddleware: ClientMiddleware {
    let tokenStore: any TokenStore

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
        var authorized = request
        authorized.headerFields[.authorization] = "Bearer \(tokens.accessToken)"
        return try await next(authorized, body, baseURL)
    }
}
