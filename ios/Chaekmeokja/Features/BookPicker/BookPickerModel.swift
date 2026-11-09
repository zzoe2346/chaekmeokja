import APIClient
import Foundation
import Observation

/// 책 고르기 시트(`v2-BookPicker`) 화면 모델. 책을 누르면 `POST /sessions`.
@MainActor
@Observable
final class BookPickerModel {
    /// "마지막으로 읽은 책". 읽는 책 첫 쪽의 첫 책이 `lastReadAt`을 가지면 그 책.
    private(set) var lastReadBook: Book?
    /// "읽는 중". 마지막으로 읽은 책을 뺀 나머지, 서버 순서(최근 순).
    private(set) var readingBooks: [Book] = []
    private(set) var isFinishedExpanded = false
    private(set) var finishedBooks: [Book] = []
    /// 세션 시작 요청 중. 모든 줄이 꺼진다.
    private(set) var isStarting = false
    /// 시트 위 문구(404, 연결 실패, 5xx).
    private(set) var message: String?

    private var hasAppeared = false
    private var readingNextCursor: String?
    private var finishedNextCursor: String?
    private var isLoadingReading = false
    private var isLoadingFinished = false

    private let booksAPI: any BooksAPI
    private let sessionStartAPI: any SessionStartAPI
    private let finishedBookCount: Int
    private let onStarted: @MainActor (String) -> Void
    private let onAddBook: @MainActor () -> Void

    /// - Parameters:
    ///   - finishedBookCount: 서재의 다 읽은 책 수. 접힌 칸 제목에 쓴다.
    ///   - onStarted: 시작한 세션 ID(201) 또는 이미 열린 세션 ID(409). 부르는 쪽이 시트를 닫고 세션 화면을 띄운다.
    ///   - onAddBook: "새 책 추가".
    init(
        booksAPI: any BooksAPI,
        sessionStartAPI: any SessionStartAPI,
        finishedBookCount: Int,
        onStarted: @escaping @MainActor (String) -> Void = { _ in },
        onAddBook: @escaping @MainActor () -> Void = {}
    ) {
        self.booksAPI = booksAPI
        self.sessionStartAPI = sessionStartAPI
        self.finishedBookCount = finishedBookCount
        self.onStarted = onStarted
        self.onAddBook = onAddBook
    }

    /// 목록 한 쪽 크기(`conventions.md` "페이지네이션" 기본값).
    private static let pageSize = 20

    var finishedHeaderText: String? {
        finishedBookCount > 0 ? "다 읽은 책 \(finishedBookCount)권" : nil
    }

    var hasAddBookRow: Bool { true }

    // MARK: 불러오기

    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        await reloadReading()
    }

    /// 읽는 책 첫 쪽을 다시 받는다.
    private func reloadReading() async {
        isLoadingReading = true
        defer { isLoadingReading = false }
        guard let page = try? await booksAPI.books(status: .reading, cursor: nil, limit: Self.pageSize) else {
            if lastReadBook == nil, readingBooks.isEmpty { message = "책을 불러오지 못했어요. 당겨서 다시 해 주세요" }
            return
        }
        if let first = page.items.first, first.lastReadAt != nil {
            lastReadBook = first
            readingBooks = Array(page.items.dropFirst())
        } else {
            lastReadBook = nil
            readingBooks = page.items
        }
        readingNextCursor = page.nextCursor
    }

    /// 당겨서 새로 고침.
    func refresh() async {
        message = nil
        await reloadReading()
    }

    func loadMoreReading() async {
        guard !isLoadingReading, let cursor = readingNextCursor else { return }
        isLoadingReading = true
        defer { isLoadingReading = false }
        guard let page = try? await booksAPI.books(status: .reading, cursor: cursor, limit: Self.pageSize) else {
            return
        }
        let known = Set(readingBooks.map(\.id) + [lastReadBook?.id].compactMap { $0 })
        readingBooks += page.items.filter { !known.contains($0.id) }
        readingNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    func expandFinished() async {
        guard !isFinishedExpanded else { return }
        isFinishedExpanded = true
        isLoadingFinished = true
        defer { isLoadingFinished = false }
        guard let page = try? await booksAPI.books(status: .finished, cursor: nil, limit: Self.pageSize) else {
            // 못 받으면 접어 두어 다시 펼칠 때 다시 부른다.
            isFinishedExpanded = false
            return
        }
        finishedBooks = page.items
        finishedNextCursor = page.nextCursor
    }

    func loadMoreFinished() async {
        guard isFinishedExpanded, !isLoadingFinished, let cursor = finishedNextCursor else { return }
        isLoadingFinished = true
        defer { isLoadingFinished = false }
        guard let page = try? await booksAPI.books(status: .finished, cursor: cursor, limit: Self.pageSize) else {
            return
        }
        let known = Set(finishedBooks.map(\.id))
        finishedBooks += page.items.filter { !known.contains($0.id) }
        finishedNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    // MARK: 시작

    func start(bookId: String) async {
        guard !isStarting else { return }
        isStarting = true
        defer { isStarting = false }
        message = nil
        do {
            let session = try await sessionStartAPI.startSession(bookId: bookId)
            onStarted(session.id)
        } catch SessionStartError.alreadyOpen(let sessionId) {
            onStarted(sessionId)
        } catch APIError.server(status: 404, _, _) {
            message = "책을 찾지 못했어요"
            await reloadReading()
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
    }

    func addNewBook() {
        // 시작 요청 중에는 시트를 바꾸지 않는다. 응답이 오면 세션 화면이 뜬다.
        guard !isStarting else { return }
        onAddBook()
    }
}

/// 세션 시작 API가 없는 자리(미리 보기, 서재 칸만 보는 테스트).
struct NoSessionStartAPI: SessionStartAPI {
    func startSession(bookId: String) async throws -> ReadingSession {
        throw APIError.unexpected(status: 0)
    }
}

extension BookPickerModel: CustomStringConvertible {
    nonisolated var description: String { "BookPickerModel" }
}
