import Foundation
import HTTPTypes
import OpenAPIRuntime
import Synchronization

/// 되짚어 보기 조회 테스트가 쓰는 가짜 전송. 응답 헤더(`ETag`)를 줄 수 있다.

/// 돌려줄 것. 응답(상태, JSON 본문, 헤더) 또는 던질 에러.
enum ReviewReply: Sendable {
    case response(status: Int, json: String?, headers: [String: String])
    case failure(any Error & Sendable)

    /// `application/json` 본문과 헤더가 있는 응답.
    static func json(_ status: Int, _ body: String, headers: [String: String] = [:]) -> ReviewReply {
        .response(status: status, json: body, headers: headers)
    }

    /// 본문 없는 응답(예: 304).
    static func empty(_ status: Int, headers: [String: String] = [:]) -> ReviewReply {
        .response(status: status, json: nil, headers: headers)
    }
}

/// 넣은 응답을 차례로 돌려주고, 받은 요청을 받은 순서대로 남긴다. 다 쓰면 `FakeTransportError.noReplyLeft`.
final class ReviewFakeTransport: ClientTransport, Sendable {
    private struct State {
        var replies: [ReviewReply]
        var requests: [RecordedRequest] = []
    }

    private let state: Mutex<State>

    init(replies: [ReviewReply]) {
        self.state = Mutex(State(replies: replies))
    }

    /// 지금까지 받은 요청, 받은 순서대로.
    var requests: [RecordedRequest] {
        state.withLock { $0.requests }
    }

    var callCount: Int {
        state.withLock { $0.requests.count }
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
        let reply: ReviewReply? = state.withLock { state in
            state.requests.append(recorded)
            return state.replies.isEmpty ? nil : state.replies.removeFirst()
        }
        guard let reply else { throw FakeTransportError.noReplyLeft(operationID: operationID) }

        switch reply {
        case .failure(let error):
            throw error
        case .response(let status, let json, let headers):
            var fields = HTTPFields()
            for (name, value) in headers {
                if let fieldName = HTTPField.Name(name) {
                    fields[fieldName] = value
                }
            }
            guard let json else {
                return (HTTPResponse(status: .init(code: status), headerFields: fields), nil)
            }
            fields[.contentType] = "application/json"
            return (HTTPResponse(status: .init(code: status), headerFields: fields), HTTPBody(json))
        }
    }
}
