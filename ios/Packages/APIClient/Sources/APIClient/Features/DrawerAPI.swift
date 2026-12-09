import Foundation

/// 서랍 묶음 한 개(`GET /drawer`의 항목). 책을 정하지 않은 스캔 세션이다.
public struct DrawerItem: Sendable, Equatable, Identifiable {
    public var sessionId: String
    /// 찍은 때(세션 시작 시각).
    public var capturedAt: Date
    public var photoCount: Int
    /// 앞에서 몇 장의 사진 ID, 찍은 순서.
    public var photoIds: [String]

    public var id: String { sessionId }

    public init(sessionId: String, capturedAt: Date, photoCount: Int, photoIds: [String]) {
        self.sessionId = sessionId
        self.capturedAt = capturedAt
        self.photoCount = photoCount
        self.photoIds = photoIds
    }
}

/// `GET /drawer`의 응답.
public struct DrawerList: Sendable, Equatable {
    /// 최근 묶음부터, 서버 상한까지.
    public var items: [DrawerItem]
    /// 서랍 전체 사진 수. `items`가 상한에서 잘려도 모두 센다.
    public var pageCount: Int

    public init(items: [DrawerItem], pageCount: Int) {
        self.items = items
        self.pageCount = pageCount
    }
}

/// 서랍과 스캔: 책 없이 찍어 둔 묶음, 사진부터 찍은 세션.
public protocol DrawerAPI: Sendable {
    /// `POST /sessions {}`: 책 없는 세션(서랍 묶음)을 만든다. 서버가 스캔으로 적는다.
    /// - Throws: `APIError`
    func startDrawerSession() async throws -> ReadingSession
    /// `POST /sessions { bookId, scan: true }`: 스캔으로 찍은 사진을 그 책 세션으로 만든다. 통계에 들어가지 않는다.
    /// - Throws: 열린 세션이 있고 `details.sessionId`가 오면 `SessionStartError.alreadyOpen`. 그 밖은 `APIError`
    func startScanSession(bookId: String) async throws -> ReadingSession
    /// `GET /drawer`.
    /// - Throws: `APIError`
    func drawer() async throws -> DrawerList
    /// `PATCH /sessions/{sessionId}/book { bookId }`: 서랍 묶음에 책을 정한다.
    /// - Throws: `APIError`
    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession
}

extension APIService: DrawerAPI {
    public func startDrawerSession() async throws -> ReadingSession {
        let output: Operations.sessionStart.Output
        do {
            output = try await client.sessionStart(body: .json(.init(bookId: nil, scan: true)))
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .created(let created):
            guard case .json(let body) = created.body else { throw APIError.unexpected(status: 201) }
            return try ReadingSession(response: body, status: 201)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }

    public func startScanSession(bookId: String) async throws -> ReadingSession {
        let output: Operations.sessionStart.Output
        do {
            output = try await client.sessionStart(body: .json(.init(bookId: bookId, scan: true)))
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

    public func drawer() async throws -> DrawerList {
        let output: Operations.drawerGet.Output
        do {
            output = try await client.drawerGet()
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            let items = body.items.map {
                DrawerItem(
                    sessionId: $0.sessionId, capturedAt: $0.capturedAt, photoCount: Int($0.photoCount),
                    photoIds: $0.photoIds)
            }
            return DrawerList(items: items, pageCount: Int(body.pageCount))
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }

    public func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        let output: Operations.sessionChooseBook.Output
        do {
            output = try await client.sessionChooseBook(
                path: .init(sessionId: sessionId), body: .json(.init(bookId: bookId)))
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
