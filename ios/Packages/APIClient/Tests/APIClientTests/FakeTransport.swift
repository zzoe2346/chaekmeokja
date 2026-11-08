import Foundation
import HTTPTypes
import OpenAPIRuntime
import Synchronization

/// 가짜 전송이 받은 요청 하나.
struct RecordedRequest: Sendable {
    let method: HTTPRequest.Method
    let path: String
    let headerFields: HTTPFields
    let body: Data?
    let operationID: String

    /// 이름으로 헤더 값을 찾는다. 없으면 nil.
    func header(_ name: String) -> String? {
        guard let fieldName = HTTPField.Name(name) else { return nil }
        return headerFields[fieldName]
    }
}

/// 가짜 전송이 돌려줄 것. 응답(상태, JSON 본문) 또는 던질 에러.
enum FakeReply: Sendable {
    case response(status: Int, json: String?)
    case failure(any Error & Sendable)

    /// `application/json` 본문이 있는 응답.
    static func json(_ status: Int, _ body: String) -> FakeReply {
        .response(status: status, json: body)
    }

    /// 본문 없는 응답(예: 204).
    static func empty(_ status: Int) -> FakeReply {
        .response(status: status, json: nil)
    }
}

enum FakeTransportError: Error, Sendable {
    /// 미리 넣은 응답을 다 썼는데 요청이 또 왔다.
    case noReplyLeft(operationID: String)
}

/// 테스트용 `ClientTransport`.
///
/// - 받은 요청을 받은 순서대로 `requests`에 남긴다.
/// - `replies`로 만들면 미리 넣은 응답을 차례로 돌려준다. 다 쓰면 `FakeTransportError.noReplyLeft`를 던진다.
/// - `handler`로 만들면 요청마다 그 함수가 응답을 정한다(동시 요청, 헤더에 따른 응답 등).
/// - 잠금으로 기록하므로 동시 호출에도 안전하다.
final class FakeTransport: ClientTransport, Sendable {
    private struct State {
        var replies: [FakeReply]
        var requests: [RecordedRequest] = []
    }

    private let state: Mutex<State>
    private let handler: (@Sendable (RecordedRequest) async throws -> FakeReply)?

    init(replies: [FakeReply] = []) {
        self.state = Mutex(State(replies: replies))
        self.handler = nil
    }

    init(handler: @escaping @Sendable (RecordedRequest) async throws -> FakeReply) {
        self.state = Mutex(State(replies: []))
        self.handler = handler
    }

    /// 지금까지 받은 요청, 받은 순서대로.
    var requests: [RecordedRequest] {
        state.withLock { $0.requests }
    }

    /// 받은 요청 수.
    var callCount: Int {
        state.withLock { $0.requests.count }
    }

    /// 응답을 뒤에 더 넣는다.
    func enqueue(_ replies: FakeReply...) {
        state.withLock { $0.replies.append(contentsOf: replies) }
    }

    func send(
        _ request: HTTPRequest,
        body: HTTPBody?,
        baseURL: URL,
        operationID: String
    ) async throws -> (HTTPResponse, HTTPBody?) {
        var bytes: Data?
        if let body {
            bytes = Data(try await [UInt8](collecting: body, upTo: .max))
        }
        let recorded = RecordedRequest(
            method: request.method,
            path: request.path ?? "",
            headerFields: request.headerFields,
            body: bytes,
            operationID: operationID
        )

        let queued: FakeReply? = state.withLock { state in
            state.requests.append(recorded)
            return state.replies.isEmpty ? nil : state.replies.removeFirst()
        }

        let reply: FakeReply
        if let handler {
            reply = try await handler(recorded)
        } else if let queued {
            reply = queued
        } else {
            throw FakeTransportError.noReplyLeft(operationID: operationID)
        }

        switch reply {
        case .failure(let error):
            throw error
        case .response(let status, let json):
            var fields = HTTPFields()
            guard let json else {
                return (HTTPResponse(status: .init(code: status), headerFields: fields), nil)
            }
            fields[.contentType] = "application/json"
            return (HTTPResponse(status: .init(code: status), headerFields: fields), HTTPBody(json))
        }
    }
}
