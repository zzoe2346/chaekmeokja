import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 책 고르기 테스트가 쓰는 가짜와 도우미.

/// `POST /sessions` 가짜가 돌려줄 것.
enum SessionStartReply: Sendable {
    /// 201, 이 ID의 열린 세션.
    case started(sessionId: String)
    /// 던질 에러(`APIError`, `SessionStartError`).
    case failure(any Error & Sendable)
}

/// `POST /sessions` 가짜. 넣은 응답을 차례로 돌려주고(하나 남으면 계속), 받은 `bookId`를 남긴다.
///
/// `holdFirst`면 첫 호출은 `release()`를 부를 때까지 끝나지 않는다.
final class FakeSessionStartAPI: SessionStartAPI, Sendable {
    private struct State {
        var replies: [SessionStartReply]
        var bookIds: [String] = []
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let holdFirst: Bool

    init(holdFirst: Bool = false, _ replies: SessionStartReply...) {
        self.holdFirst = holdFirst
        self.state = Mutex(State(replies: replies))
    }

    /// 받은 `bookId`, 받은 순서대로.
    var bookIds: [String] {
        state.withLock { $0.bookIds }
    }

    var callCount: Int {
        state.withLock { $0.bookIds.count }
    }

    /// 멈춰 둔 첫 호출을 끝낸다.
    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func startSession(bookId: String) async throws -> ReadingSession {
        let (isFirst, reply) = state.withLock { state in
            state.bookIds.append(bookId)
            let reply = state.replies.count > 1 ? state.replies.removeFirst() : state.replies[0]
            return (state.bookIds.count == 1, reply)
        }
        if holdFirst, isFirst {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        switch reply {
        case .started(let sessionId):
            return ReadingSession(
                id: sessionId,
                bookId: bookId,
                status: .open,
                startedAt: BookPickerFixtures.startedAt,
                endedAt: nil,
                photoCount: 0
            )
        case .failure(let error):
            throw error
        }
    }
}

/// 서재가 띄우라고 한 세션 화면을 남긴다.
@MainActor
final class SessionPresentRecorder {
    private(set) var routes: [SessionRoute] = []

    func record(_ route: SessionRoute) {
        routes.append(route)
    }
}

enum BookPickerFixtures {
    static let startedAt = LibraryFixtures.date("2026-11-09T01:00:00Z")
    static let lastReadAt = LibraryFixtures.date("2026-11-08T12:00:00Z")

    static let offline = APIError.network(.notConnectedToInternet)
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")

    /// 읽는 책 `bk_<시작>`부터 `count`권. 첫 책만 `firstLastReadAt`을 갖는다.
    static func readingBooks(from start: Int = 1, count: Int, firstLastReadAt: Date?) -> [Book] {
        (start..<(start + count)).map { number in
            Book(
                id: "bk_\(number)",
                title: "책 \(number)",
                author: nil,
                highlightCount: number,
                lastReadAt: number == start ? firstLastReadAt : nil
            )
        }
    }

    /// 다 읽은 책 `bk_f<시작>`부터 `count`권.
    static func finishedBooks(from start: Int = 1, count: Int) -> [Book] {
        (start..<(start + count)).map { number in
            Book(id: "bk_f\(number)", title: "다 읽은 책 \(number)", author: nil, highlightCount: 0)
        }
    }
}

/// 책 고르기 화면 모델 하나와 그 가짜.
@MainActor
struct BookPickerHarness {
    let model: BookPickerModel
    let booksAPI: FakeBookListAPI
    let sessionStartAPI: FakeSessionStartAPI
    let startedSessionIds: StartedSessionRecorder

    init(
        booksAPI: FakeBookListAPI,
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_new")),
        finishedBookCount: Int
    ) {
        let recorder = StartedSessionRecorder()
        self.booksAPI = booksAPI
        self.sessionStartAPI = sessionStartAPI
        self.startedSessionIds = recorder
        self.model = BookPickerModel(
            store: DataStore(booksAPI: booksAPI),
            sessionStartAPI: sessionStartAPI,
            finishedBookCount: finishedBookCount,
            onStarted: { id in recorder.record(id) }
        )
    }
}

/// 책 고르기의 `onStarted`로 받은 세션 ID를 남긴다.
@MainActor
final class StartedSessionRecorder {
    private(set) var ids: [String] = []

    func record(_ id: String) {
        ids.append(id)
    }
}

/// 서재 화면 모델과 책 목록·세션 시작 가짜. 캐시는 임시 폴더에 둔다.
@MainActor
struct BookPickerLibraryHarness {
    let model: LibraryModel
    let libraryAPI: FakeLibraryAPI
    let booksAPI: FakeBookListAPI
    let sessionStartAPI: FakeSessionStartAPI
    let presented: SessionPresentRecorder

    init(
        library: Library,
        booksAPI: FakeBookListAPI = FakeBookListAPI(),
        sessionStartAPI: FakeSessionStartAPI = FakeSessionStartAPI(.started(sessionId: "se_new")),
        directory: URL
    ) {
        let presented = SessionPresentRecorder()
        self.libraryAPI = FakeLibraryAPI(.success(library))
        self.booksAPI = booksAPI
        self.sessionStartAPI = sessionStartAPI
        self.presented = presented
        self.model = LibraryModel(
            libraryAPI: libraryAPI,
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            sessionStartAPI: sessionStartAPI,
            presentSession: { route in presented.record(route) },
            store: DataStore(booksAPI: booksAPI)
        )
    }

    /// 서재를 불러오고 독서 시작을 누른다. 책 고르기가 열리면 그 목록도 불러온다.
    func tapStartReading() async {
        await model.onAppear()
        model.startReading()
        await model.bookPicker?.onAppear()
    }
}

enum BookPickerWaiting {
    /// `condition`이 참이 될 때까지 기다린다(넉넉히 양보한 뒤 그만둔다).
    @MainActor
    static func until(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 뒤에서 도는 일이 있으면 끝나도록 넉넉히 양보한다. "더 부르지 않음"을 볼 때 쓴다.
    @MainActor
    static func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
