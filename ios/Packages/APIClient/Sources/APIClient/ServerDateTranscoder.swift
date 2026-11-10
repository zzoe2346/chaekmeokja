import Foundation
import OpenAPIRuntime

/// 생성 클라이언트의 날짜 변환. 서버는 소수 초가 있는 시각(`2026-11-10T11:38:31.393699Z`)도,
/// 없는 시각(`2026-11-10T11:38:31Z`)도 보낸다. 기본 `.iso8601`은 소수 초를 읽지 못해 응답 전체가 실패했다.
/// 원시 JSON 쪽(`RawJSON.decoder`)과 같은 규칙으로 읽는다.
struct ServerDateTranscoder: DateTranscoder {
    func encode(_ date: Date) throws -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    func decode(_ text: String) throws -> Date {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) ?? ISO8601DateFormatter().date(from: text) {
            return date
        }
        throw DecodingError.dataCorrupted(.init(codingPath: [], debugDescription: "날짜가 아니다"))
    }
}

extension Configuration {
    /// 생성 클라이언트가 모두 쓰는 설정.
    static let server = Configuration(dateTranscoder: ServerDateTranscoder())
}
