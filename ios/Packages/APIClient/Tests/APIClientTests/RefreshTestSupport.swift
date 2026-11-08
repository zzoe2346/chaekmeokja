import APIClient
import Foundation
import Synchronization

/// 갱신 테스트가 쓰는 도우미. 동시 요청의 순서를 만들고 결과를 한 모양으로 모은다.

/// 한 번 열면 계속 열려 있는 문. 가짜 전송이 응답을 붙잡아 둘 때 쓴다.
final class TestGate: Sendable {
    private let opened = Mutex(false)

    func open() {
        opened.withLock { $0 = true }
    }

    var isOpen: Bool {
        opened.withLock { $0 }
    }

    /// 열릴 때까지 기다린다. 구현이 끝내 열지 못해도 테스트가 멈추지 않도록 `timeout` 뒤에는 그냥 돌아간다.
    func wait(timeout: Duration = .seconds(2)) async {
        await waitUntil(timeout: timeout) { self.isOpen }
    }
}

/// 동시 요청에서 세는 수.
final class TestCounter: Sendable {
    private let value = Mutex(0)

    /// 하나 올리고 올린 뒤의 값을 돌려준다.
    @discardableResult
    func increment() -> Int {
        value.withLock { value in
            value += 1
            return value
        }
    }

    var current: Int {
        value.withLock { $0 }
    }
}

/// 조건이 참이 될 때까지 짧게 쉬며 본다. `timeout`이 지나면 그냥 돌아간다.
func waitUntil(timeout: Duration = .seconds(2), _ condition: @Sendable () -> Bool) async {
    let clock = ContinuousClock()
    let deadline = clock.now.advanced(by: timeout)
    while !condition() && clock.now < deadline {
        try? await Task.sleep(for: .milliseconds(5))
    }
}

/// `within` 안에 온 첫 이벤트. 아무것도 오지 않으면 nil.
func firstEvent(in events: AsyncStream<AuthEvent>, within: Duration = .milliseconds(200)) async -> AuthEvent? {
    await withTaskGroup(of: AuthEvent?.self) { group in
        group.addTask {
            for await event in events {
                return event
            }
            return nil
        }
        group.addTask {
            try? await Task.sleep(for: within)
            return nil
        }
        let first = await group.next() ?? nil
        group.cancelAll()
        return first
    }
}

/// `meMe` 호출 결과. 성공(200)이거나, 던진 에러나 `default` 응답을 바꾼 `APIError`.
enum MeOutcome: Equatable, Sendable {
    case ok(id: String)
    case failed(APIError)
}

/// `meMe`를 부르고 결과를 `MeOutcome`으로 모은다.
///
/// 실패를 응답(`default`)으로 돌려주든 에러로 던지든 같은 `APIError`로 본다.
func meOutcome(_ client: Client) async -> MeOutcome {
    do {
        let output = try await client.meMe()
        switch output {
        case .ok(let ok):
            do {
                return .ok(id: try ok.body.json.id)
            } catch {
                return .failed(APIError.from(error))
            }
        case .default(let statusCode, let response):
            do {
                return .failed(APIError.from(statusCode: statusCode, body: try response.body.json))
            } catch {
                return .failed(.unexpected(status: statusCode))
            }
        }
    } catch {
        return .failed(APIError.from(error))
    }
}

/// 테스트 중에 바꾸는 값 하나(예: 가짜 서버가 받아 주는 토큰).
final class TestValue: Sendable {
    private let value: Mutex<String>

    init(_ value: String) {
        self.value = Mutex(value)
    }

    var current: String {
        value.withLock { $0 }
    }

    func set(_ newValue: String) {
        value.withLock { $0 = newValue }
    }
}
