import APIClient
import Foundation

/// 앱을 열 때 부르는 두 요청(`/app-config`, `GET /me`)의 제한 시간.
///
/// 서버가 답하지 않으면 시작 화면에 오래 머물지 않고 연결 실패와 같은 길로 간다(IOS-17, AUTH-02).
/// 다른 요청은 이 제한 시간을 지나지 않는다.
enum LaunchTimeout {
    /// 시작 요청 하나를 기다리는 시간.
    ///
    /// `/app-config`를 받기 전에 써야 해서 앱 설정으로 받지 않는다(정책 숫자 규칙의 예외, 2026-11-16-ios-qa13-start spec Decisions).
    static let limit: Duration = .seconds(5)

    /// `operation`을 `limit`과 경주시킨다. 먼저 끝난 쪽을 쓰고 남은 쪽은 취소한다.
    ///
    /// - Throws: 시간이 지나면 `APIError.network(.timedOut)`. 그 전에 `operation`이 던진 오류는 그대로.
    static func run<T: Sendable>(
        clock: any Clock<Duration>,
        operation: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T?.self) { group in
            group.addTask { try await operation() }
            group.addTask {
                try await clock.sleep(for: limit)
                return nil
            }
            defer { group.cancelAll() }
            guard let first = try await group.next(), let value = first else {
                throw APIError.network(.timedOut)
            }
            return value
        }
    }
}
