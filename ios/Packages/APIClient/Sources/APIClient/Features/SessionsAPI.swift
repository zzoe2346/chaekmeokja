import Foundation

/// 독서 세션 상태(서버 `SessionStatus`).
public enum SessionStatus: String, Sendable, Equatable {
    case open
    case reviewing
    case done
}

/// 독서 세션 한 개(`POST /sessions`, `GET /sessions/{id}`, `POST …/end`의 응답).
public struct ReadingSession: Sendable, Equatable {
    public var id: String
    /// 서랍 묶음(책을 정하지 않은 스캔 세션)이면 nil.
    public var bookId: String?
    public var status: SessionStatus
    public var startedAt: Date
    public var endedAt: Date?
    /// 서버에 등록된 사진 수.
    public var photoCount: Int

    public init(
        id: String, bookId: String?, status: SessionStatus, startedAt: Date, endedAt: Date?, photoCount: Int
    ) {
        self.id = id
        self.bookId = bookId
        self.status = status
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.photoCount = photoCount
    }
}

/// 세션 시작이 이미 열린 세션으로 막혔을 때 던진다.
public enum SessionStartError: Error, Equatable, Sendable {
    /// 409 `SESSION_ALREADY_OPEN`의 `details.sessionId`.
    case alreadyOpen(sessionId: String)
}

/// 독서 시작.
public protocol SessionStartAPI: Sendable {
    /// `POST /sessions { bookId }`.
    /// - Throws: 열린 세션이 있고 `details.sessionId`가 오면 `SessionStartError.alreadyOpen`. 그 밖은 `APIError`
    func startSession(bookId: String) async throws -> ReadingSession
}

extension APIService: SessionStartAPI {
    public func startSession(bookId: String) async throws -> ReadingSession {
        let output: Operations.sessionStart.Output
        do {
            output = try await client.sessionStart(body: .json(.init(bookId: bookId)))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .created(let created):
            guard case .json(let body) = created.body else { throw APIError.unexpected(status: 201) }
            return try ReadingSession(response: body, status: 201)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            if statusCode == 409, body.code == "SESSION_ALREADY_OPEN",
                let sessionId = body.details?.value["sessionId"] as? String
            {
                throw SessionStartError.alreadyOpen(sessionId: sessionId)
            }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

/// 독서 중 화면(S05)의 세션 읽기와 독서 끝.
public protocol SessionReadingAPI: Sendable {
    /// `GET /sessions/{id}`.
    /// - Throws: `APIError`
    func session(id: String) async throws -> ReadingSession
    /// `POST /sessions/{id}/end { endedAt }`. 이미 끝난 세션도 지금 값을 200으로 준다(멱등).
    /// - Throws: `APIError`
    func endSession(id: String, endedAt: Date) async throws -> ReadingSession
}

extension APIService: SessionReadingAPI {
    public func session(id: String) async throws -> ReadingSession {
        let output: Operations.sessionGet.Output
        do {
            output = try await client.sessionGet(path: .init(sessionId: id))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return try ReadingSession(response: body, status: 200)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }

    public func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        let output: Operations.sessionEnd.Output
        do {
            output = try await client.sessionEnd(
                path: .init(sessionId: id),
                body: .json(.init(endedAt: endedAt.formatted(.iso8601)))
            )
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return try ReadingSession(response: body, status: 200)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

/// 독서 중 화면(S05)의 독서 취소.
public protocol SessionCancelAPI: Sendable {
    /// `POST /sessions/{id}/cancel`. 204면 돌아온다.
    /// - Throws: `APIError` (404 NOT_FOUND, 409 SESSION_CLOSED 등)
    func cancelSession(id: String) async throws
}

extension APIService: SessionCancelAPI {
    public func cancelSession(id: String) async throws {
        let output: Operations.sessionCancel.Output
        do {
            output = try await client.sessionCancel(path: .init(sessionId: id))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .noContent:
            return
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}

extension ReadingSession {
    init(response: Components.Schemas.SessionResponse, status code: Int) throws {
        guard let status = SessionStatus(rawValue: response.status) else { throw APIError.unexpected(status: code) }
        self.init(
            id: response.id,
            bookId: response.bookId,
            status: status,
            startedAt: response.startedAt,
            endedAt: response.endedAt,
            photoCount: Int(response.photoCount)
        )
    }
}
