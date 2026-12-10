import APIClient
import DesignSystem
import Foundation
import Observation

/// 책 고르기 시트(`v2-BookPicker`) 화면 모델. 책을 누르면 `POST /sessions`.
@MainActor
@Observable
final class BookPickerModel {
    /// "마지막으로 읽은 책". 읽는 책 첫 쪽의 첫 책이 `lastReadAt`을 가지면 그 책. 값은 `DataStore`에서 읽는다.
    var lastReadBook: Book? { lastReadBookId.flatMap { store.book(id: $0) } }
    /// "읽는 중". 마지막으로 읽은 책을 뺀 나머지, 서버 순서(최근 순).
    var readingBooks: [Book] { readingBookIds.compactMap { store.book(id: $0) } }
    private(set) var isFinishedExpanded = false
    var finishedBooks: [Book] { finishedBookIds.compactMap { store.book(id: $0) } }
    /// 받은 책의 ID, 받은 순서. 책 값(제목 등)은 `DataStore`가 갖고, 다른 화면에서 고치거나 지우면 바로 바뀐다.
    private var lastReadBookId: String?
    private var readingBookIds: [String] = []
    private var finishedBookIds: [String] = []
    /// 세션 시작 요청 중. 모든 줄이 꺼진다.
    private(set) var isStarting = false
    /// 세션 시작 요청 중인 책. 그 줄 오른쪽에 돌림표가 돈다(SEO-231).
    private(set) var startingBookId: String?
    /// 읽는 중 다음 쪽을 받는 중. 끝 줄 자리에 작은 돌림표(SEO-231). 첫 쪽 받기는 넣지 않는다.
    private(set) var isLoadingMoreReading = false
    /// 다 읽은 책 다음 쪽을 받는 중. 끝 줄 자리에 작은 돌림표(SEO-231).
    private(set) var isLoadingMoreFinished = false
    /// 시트 위 문구(404, 연결 실패, 5xx).
    private(set) var message: String?
    /// 읽는 책 첫 쪽을 받지 못했고 보일 책이 없다. "책을 불러오지 못했어요" 아래에 "다시 해 보기"를 보인다(SEO-230).
    private(set) var isLoadFailed = false

    /// 시트 안 스택에 쌓는 화면.
    enum Route: Hashable {
        /// 책 추가(S04, 시작 모드)
        case bookAdd
    }

    /// 시트 안 스택의 경로. "새 책 추가"는 시트를 바꾸지 않고 여기에 책 추가를 쌓는다(SEO-209).
    var path: [Route] = []
    /// 쌓은 책 추가의 화면 모델. 뒤로 갔다가 다시 쌓아도 쓰던 제목이 남는다. 시트를 닫으면 고르기 모델과 함께 버린다.
    private(set) var bookAdd: BookAddModel?

    private var hasAppeared = false
    private var readingNextCursor: String?
    private var finishedNextCursor: String?
    private var isLoadingReading = false
    private var isLoadingFinished = false

    private let store: DataStore
    private let sessionStartAPI: any SessionStartAPI
    let finishedBookCount: Int
    private let onStarted: @MainActor (String) -> Void
    private let onAddBook: @MainActor () -> Void

    /// - Parameters:
    ///   - finishedBookCount: 서재의 다 읽은 책 수. 접힌 칸 제목에 쓴다.
    ///   - onStarted: 시작한 세션 ID(201) 또는 이미 열린 세션 ID(409). 부르는 쪽이 시트를 닫고 세션 화면을 띄운다.
    ///   - onAddBook: "책 추가".
    ///   - makeBookAdd: 시트 안에 쌓을 책 추가 모델을 만든다. nil이면 쌓지 않고 `onAddBook`만 부른다.
    init(
        store: DataStore,
        sessionStartAPI: any SessionStartAPI,
        finishedBookCount: Int,
        onStarted: @escaping @MainActor (String) -> Void = { _ in },
        onAddBook: @escaping @MainActor () -> Void = {},
        makeBookAdd: @escaping @MainActor () -> BookAddModel? = { nil },
        title: String = String(localized: .bookPickerTitle),
        onDefer: (@MainActor () -> Void)? = nil,
        onPick: (@MainActor (String) -> Void)? = nil
    ) {
        self.title = title
        self.onPick = onPick
        self.onDefer = onDefer
        self.store = store
        self.sessionStartAPI = sessionStartAPI
        self.finishedBookCount = finishedBookCount
        self.onStarted = onStarted
        self.onAddBook = onAddBook
        self.makeBookAdd = makeBookAdd
    }

    private let makeBookAdd: @MainActor () -> BookAddModel?
    /// 스캔의 "나중에 고르기"(서랍에 넣기). nil이면 줄을 그리지 않는다.
    let onDefer: (@MainActor () -> Void)?
    /// 고르기만 하는 시트(스캔 띠의 [다른 책]). 있으면 책을 눌러도 세션을 만들지 않고 이 책 ID로 부른다.
    private let onPick: (@MainActor (String) -> Void)?
    /// 시트 위 제목. 독서 시작은 "어떤 책을 읽을까요?", 스캔은 "어느 책의 쪽이에요?".
    let title: String

    /// 목록 한 쪽 크기(서버 `?limit` 기본값).
    private static let pageSize = 20

    var finishedHeaderText: String? {
        finishedBookCount > 0 ? String(localized: .bookPickerFinishedHeader(finishedBookCount)) : nil
    }

    /// 다 읽은 책 칸의 펼침 줄 이름(SEO-252). 소제목 "다 읽은 책" 아래, 접힘이면 "N권 보기", 펼침이면 "접기"(SEO-256).
    var finishedToggleText: String {
        isFinishedExpanded
            ? String(localized: .libraryCollapse) : String(localized: .bookPickerFinishedShow(finishedBookCount))
    }

    /// 책 추가 버튼(오른쪽 위 +, SEO-256)을 보이는지.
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
        guard let page = try? await store.loadBooks(status: .reading, cursor: nil, limit: Self.pageSize) else {
            if lastReadBook == nil, readingBooks.isEmpty {
                message = String(localized: .bookPickerLoadFailed)
                isLoadFailed = true
            }
            return
        }
        isLoadFailed = false
        let ids = page.items.map(\.id)
        // 받은 책 줄이 한꺼번에 튀어나오지 않게 흐려지며 채운다.
        DSMotion.perform {
            if let first = page.items.first, first.lastReadAt != nil {
                lastReadBookId = first.id
                readingBookIds = Array(ids.dropFirst())
            } else {
                lastReadBookId = nil
                readingBookIds = ids
            }
        }
        readingNextCursor = page.nextCursor
    }

    /// 당겨서 새로 고침.
    func refresh() async {
        message = nil
        await reloadReading()
    }

    /// 불러오기 실패의 "다시 해 보기".
    func retry() async {
        guard !isLoadingReading else { return }
        message = nil
        await reloadReading()
    }

    func loadMoreReading() async {
        guard !isLoadingReading, let cursor = readingNextCursor else { return }
        isLoadingReading = true
        isLoadingMoreReading = true
        defer {
            isLoadingReading = false
            isLoadingMoreReading = false
        }
        guard let page = try? await store.loadBooks(status: .reading, cursor: cursor, limit: Self.pageSize) else {
            return
        }
        let known = Set(readingBookIds + [lastReadBookId].compactMap { $0 })
        readingBookIds += page.items.map(\.id).filter { !known.contains($0) }
        readingNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    func expandFinished() async {
        guard !isFinishedExpanded else { return }
        // 접기와 같이 펼치기도 움직임 안에서 바꾼다.
        DSMotion.perform { isFinishedExpanded = true }
        isLoadingFinished = true
        defer { isLoadingFinished = false }
        guard let page = try? await store.loadBooks(status: .finished, cursor: nil, limit: Self.pageSize) else {
            // 못 받으면 접어 두어 다시 펼칠 때 다시 부른다.
            DSMotion.perform { isFinishedExpanded = false }
            return
        }
        DSMotion.perform { finishedBookIds = page.items.map(\.id) }
        finishedNextCursor = page.nextCursor
    }

    /// 다 읽은 책을 접는다. 다시 펼치면 첫 쪽을 다시 받는다(SEO-256: 펼친 뒤 닫히지 않던 것).
    func collapseFinished() {
        DSMotion.perform { isFinishedExpanded = false }
    }

    func loadMoreFinished() async {
        guard isFinishedExpanded, !isLoadingFinished, let cursor = finishedNextCursor else { return }
        isLoadingFinished = true
        isLoadingMoreFinished = true
        defer {
            isLoadingFinished = false
            isLoadingMoreFinished = false
        }
        guard let page = try? await store.loadBooks(status: .finished, cursor: cursor, limit: Self.pageSize) else {
            return
        }
        let known = Set(finishedBookIds)
        finishedBookIds += page.items.map(\.id).filter { !known.contains($0) }
        finishedNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    // MARK: 시작

    func start(bookId: String) async {
        if let onPick {
            onPick(bookId)
            return
        }
        guard !isStarting else { return }
        isStarting = true
        startingBookId = bookId
        defer {
            isStarting = false
            startingBookId = nil
        }
        message = nil
        do {
            let session = try await sessionStartAPI.startSession(bookId: bookId)
            onStarted(session.id)
        } catch SessionStartError.alreadyOpen(let sessionId) {
            onStarted(sessionId)
        } catch APIError.server(status: 404, _, _) {
            message = String(localized: .bookPickerNotFound)
            await reloadReading()
        } catch {
            message = ErrorText.message(for: error)
        }
    }

    /// "새 책 추가". 시트 안 스택에 책 추가를 쌓는다. 시트를 닫고 새 시트를 띄우지 않는다(SEO-209).
    func addNewBook() {
        // 시작 요청 중에는 다른 화면으로 가지 않는다. 응답이 오면 세션 화면이 뜬다.
        guard !isStarting else { return }
        onAddBook()
        if bookAdd == nil { bookAdd = makeBookAdd() }
        guard bookAdd != nil else { return }
        path = [.bookAdd]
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
