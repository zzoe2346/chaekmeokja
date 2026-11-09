import APIClient
import Foundation
import Testing

@Suite
struct ActionsAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-actions-111", refreshToken: "refresh-actions-111")

    private static func date(_ text: String) -> Date {
        ISO8601DateFormatter().date(from: text)!
    }

    private static func service(_ fake: FakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    /// 요청 경로를 경로와 (풀어 쓴) 쿼리 값으로 나눈다. 쿼리 순서는 보지 않는다.
    private static func split(_ path: String) throws -> (path: String, query: [String: String]) {
        let components = try #require(URLComponents(string: path))
        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            query[item.name] = item.value
        }
        return (components.path, query)
    }

    /// 요청 본문을 JSON 객체로 읽는다.
    private static func jsonBody(_ request: RecordedRequest) throws -> [String: Any] {
        let data = try #require(request.body)
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private static func errorJSON(code: String, message: String) -> String {
        """
        { "code": "\(code)", "message": "\(message)", "details": null }
        """
    }

    private static let todoJSON = """
        {
          "id": "act_1", "content": "오늘 2분만 읽기", "status": "todo",
          "savedAt": "2026-11-07T03:00:00Z", "doneAt": null,
          "sources": [
            { "highlightId": "hl_1", "text": "작은 습관이 큰 차이를 만든다", "bookTitle": "아주 작은 습관의 힘",
              "page": 132, "deleted": false },
            { "highlightId": "hl_2", "text": "환경이 행동을 만든다", "bookTitle": "아주 작은 습관의 힘",
              "page": null, "deleted": false }
          ]
        }
        """

    private static let deletedSourceJSON = """
        {
          "id": "act_2", "content": "책상 위를 비우기", "status": "todo",
          "savedAt": "2026-11-06T03:00:00Z", "doneAt": null,
          "sources": [
            { "highlightId": null, "text": null, "bookTitle": "데미안", "page": 7, "deleted": true }
          ]
        }
        """

    private static let doneJSON = """
        {
          "id": "act_3", "content": "산책하며 생각하기", "status": "done",
          "savedAt": "2026-10-01T03:00:00Z", "doneAt": "2026-11-05T03:00:00Z",
          "sources": []
        }
        """

    private static let expectedTodo = Action(
        id: "act_1",
        content: "오늘 2분만 읽기",
        status: .todo,
        savedAt: date("2026-11-07T03:00:00Z"),
        doneAt: nil,
        sources: [
            ActionSource(
                highlightId: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132, bookTitle: "아주 작은 습관의 힘",
                deleted: false),
            ActionSource(
                highlightId: "hl_2", text: "환경이 행동을 만든다", page: nil, bookTitle: "아주 작은 습관의 힘",
                deleted: false),
        ]
    )

    private static let expectedDeletedSource = Action(
        id: "act_2",
        content: "책상 위를 비우기",
        status: .todo,
        savedAt: date("2026-11-06T03:00:00Z"),
        doneAt: nil,
        sources: [
            ActionSource(highlightId: nil, text: nil, page: 7, bookTitle: "데미안", deleted: true)
        ]
    )

    private static let expectedDone = Action(
        id: "act_3",
        content: "산책하며 생각하기",
        status: .done,
        savedAt: date("2026-10-01T03:00:00Z"),
        doneAt: date("2026-11-05T03:00:00Z"),
        sources: []
    )

    @Test(
        "MY-06 V1 ActionsAPI.list(status: .todo, limit: 20) → GET /actions?status=todo&limit=20(bookId·cursor 없음), 응답이 ActionPage로(counts, nextCursor, 지운 출처 text null 포함) / list(status: .done, limit: 20) → status=done&limit=20"
    )
    func listTodoAndDone() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                {
                  "items": [\(Self.todoJSON), \(Self.deletedSourceJSON)],
                  "nextCursor": null,
                  "counts": { "todo": 3, "done": 4 }
                }
                """
            ),
            .json(
                200,
                """
                { "items": [\(Self.doneJSON)], "nextCursor": null, "counts": { "todo": 3, "done": 4 } }
                """
            ),
        ])
        let service = Self.service(fake)

        let todo = try await service.list(status: .todo, bookId: nil, cursor: nil, limit: 20)

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "actionList")
        #expect(request.method == .get)
        #expect(request.header("Authorization") == "Bearer access-actions-111")
        let url = try Self.split(request.path)
        #expect(url.path == "/actions")
        #expect(url.query == ["status": "todo", "limit": "20"])

        #expect(todo.items == [Self.expectedTodo, Self.expectedDeletedSource])
        #expect(todo.nextCursor == nil)
        #expect(todo.counts == ActionCounts(todo: 3, done: 4))

        let done = try await service.list(status: .done, bookId: nil, cursor: nil, limit: 20)

        try #require(fake.requests.count == 2)
        let doneURL = try Self.split(fake.requests[1].path)
        #expect(doneURL.path == "/actions")
        #expect(doneURL.query == ["status": "done", "limit": "20"])
        #expect(done.items == [Self.expectedDone])
        #expect(done.counts == ActionCounts(todo: 3, done: 4))
    }

    @Test(
        "MY-06 V3 ActionsAPI.list(status: .todo, cursor: \"c1\", limit: 20) → GET /actions?status=todo&cursor=c1&limit=20, nextCursor 받은 그대로 / bookId \"bk_1\" → bookId=bk_1"
    )
    func listWithCursorAndBook() async throws {
        let fake = FakeTransport(replies: [
            .json(
                200,
                """
                { "items": [\(Self.todoJSON)], "nextCursor": "c2", "counts": { "todo": 21, "done": 0 } }
                """
            ),
            .json(
                200,
                """
                { "items": [], "nextCursor": null, "counts": { "todo": 0, "done": 0 } }
                """
            ),
        ])
        let service = Self.service(fake)

        let page = try await service.list(status: .todo, bookId: nil, cursor: "c1", limit: 20)

        try #require(fake.requests.count == 1)
        let url = try Self.split(fake.requests[0].path)
        #expect(url.path == "/actions")
        #expect(url.query == ["status": "todo", "cursor": "c1", "limit": "20"])
        #expect(page.items == [Self.expectedTodo])
        #expect(page.nextCursor == "c2")
        #expect(page.counts == ActionCounts(todo: 21, done: 0))

        let empty = try await service.list(status: .done, bookId: "bk_1", cursor: nil, limit: 3)

        try #require(fake.requests.count == 2)
        let bookURL = try Self.split(fake.requests[1].path)
        #expect(bookURL.path == "/actions")
        #expect(bookURL.query == ["status": "done", "bookId": "bk_1", "limit": "3"])
        #expect(empty.items.isEmpty)
        #expect(empty.counts == ActionCounts(todo: 0, done: 0))
    }

    @Test(
        "MY-06 V4 ActionsAPI.update(id:, content: nil, status: .done) → PATCH /actions/{id} 본문 {status: \"done\"}, content 키 없음, 200 → Action / status .todo → {status: \"todo\"}"
    )
    func updateStatusOnly() async throws {
        let doneReply = """
            {
              "id": "act_1", "content": "오늘 2분만 읽기", "status": "done",
              "savedAt": "2026-11-07T03:00:00Z", "doneAt": "2026-11-08T01:00:00Z", "sources": []
            }
            """
        let todoReply = """
            {
              "id": "act_1", "content": "오늘 2분만 읽기", "status": "todo",
              "savedAt": "2026-11-07T03:00:00Z", "doneAt": null, "sources": []
            }
            """
        let fake = FakeTransport(replies: [.json(200, doneReply), .json(200, todoReply)])
        let service = Self.service(fake)

        let done = try await service.update(id: "act_1", content: nil, status: .done)

        try #require(fake.requests.count == 1)
        let request = fake.requests[0]
        #expect(request.operationID == "actionChange")
        #expect(request.method == .patch)
        #expect(request.path == "/actions/act_1")
        #expect(request.header("Authorization") == "Bearer access-actions-111")
        let body = try Self.jsonBody(request)
        #expect(Set(body.keys) == ["status"])
        #expect(body["status"] as? String == "done")
        #expect(
            done
                == Action(
                    id: "act_1", content: "오늘 2분만 읽기", status: .done,
                    savedAt: Self.date("2026-11-07T03:00:00Z"), doneAt: Self.date("2026-11-08T01:00:00Z"),
                    sources: []))

        let todo = try await service.update(id: "act_1", content: nil, status: .todo)

        try #require(fake.requests.count == 2)
        let todoBody = try Self.jsonBody(fake.requests[1])
        #expect(Set(todoBody.keys) == ["status"])
        #expect(todoBody["status"] as? String == "todo")
        #expect(todo.status == .todo)
        #expect(todo.doneAt == nil)
    }

    @Test("MY-06 V4 ActionsAPI.update 500 → APIError.server, list 500 → APIError.server")
    func updateAndListServerError() async throws {
        let fake = FakeTransport(replies: [
            .json(500, Self.errorJSON(code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")),
            .json(500, Self.errorJSON(code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")),
        ])
        let service = Self.service(fake)

        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            _ = try await service.update(id: "act_1", content: nil, status: .done)
        }
        await #expect(throws: APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")) {
            _ = try await service.list(status: .todo, bookId: nil, cursor: nil, limit: 20)
        }
    }
}
