import Foundation
import OpenAPIRuntime

/// 화면이 받는 에러. 서버 `ErrorResponse`는 `code`로 나눈다.
///
/// 토큰을 담지 않는다. 연결 실패는 원래 에러의 종류만 남긴다(`URLError.Code`).
public enum APIError: Error, Sendable, Equatable {
    /// 서버가 `ErrorResponse`(`code`, `message`)를 준 실패.
    case server(status: Int, code: String, message: String)
    /// 서버에 닿지 못했다(연결 실패, 시간 초과).
    case network(URLError.Code)
    /// 저장한 토큰이 없거나 갱신이 거절돼 로그인이 필요하다.
    case loggedOut
    /// 응답이 계약과 다르다(본문이 `ErrorResponse`가 아님 등).
    case unexpected(status: Int)

    /// 생성된 응답의 `default(statusCode:, body)`를 바꾼다.
    public static func from(statusCode: Int, body: Components.Schemas.ErrorResponse) -> APIError {
        .server(status: statusCode, code: body.code, message: body.message)
    }

    /// 생성된 호출이 던진 에러를 바꾼다. `ClientError`는 벗겨서 본다.
    public static func from(_ error: any Error) -> APIError {
        if let apiError = error as? APIError {
            return apiError
        }
        if let urlError = error as? URLError {
            return .network(urlError.code)
        }
        if let clientError = error as? ClientError {
            if let inner = clientError.underlyingError as? APIError {
                return inner
            }
            if let urlError = clientError.underlyingError as? URLError {
                return .network(urlError.code)
            }
            if let status = clientError.response?.status.code {
                return .unexpected(status: status)
            }
            return .network(.unknown)
        }
        return .network(.unknown)
    }
}
