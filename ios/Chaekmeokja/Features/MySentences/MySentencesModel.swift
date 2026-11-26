import APIClient
import Foundation
import Observation

/// 내 문장(S12) 화면 모델. 모양은 `v2-MySentences`, `v2-MySentencesA`, `v2-MySentencesEmpty`, `v2-LoadError` 보드.
@MainActor
@Observable
final class MySentencesModel {
    typealias Phase = LoadPhase

    /// 목록 줄 하나.
    struct Row: Equatable, Identifiable {
        let id: String
        let text: String
        /// "책 제목, 132쪽", 쪽수가 없으면 "책 제목", 책이 없으면 nil.
        let source: String?
        let savedText: String

        /// 카드 아래 줄 왼쪽 출처. 화면은 출처와 날짜를 따로 그려 날짜를 오른쪽에 둔다(QA13-08).
        var sourceText: String? { source }
        /// 카드 아래 줄 오른쪽 날짜 "오늘", "3일 전".
        var dateText: String { savedText }
    }

    /// 빈 상태와 불러오지 못함의 문구.
    struct Message: Equatable {
        let title: String
        let detail: String?
    }

    /// 책 고르기 시트의 줄. `id`가 nil이면 "모든 책".
    struct BookOption: Equatable, Identifiable {
        let bookId: String?
        let title: String
        /// "N개"
        let countText: String

        var id: String { bookId ?? "" }
    }

    private(set) var phase: Phase = .loading
    /// 받은 문장, 받은 순서(최근 순).
    private var highlights: [Highlight] = []
    private var nextCursor: String?
    /// 끝까지 받은 책 목록. 받지 못했으면 nil.
    private var books: [Book]?
    /// 다음 쪽을 못 받았으면 "더 불러오지 못했어요".
    private(set) var loadMoreMessage: String?
    /// 검색이 422면 서버 `message`. 검색 칸 아래에 보인다.
    private(set) var searchError: String?

    /// 지금 거르는 책. nil이면 모든 책.
    private(set) var bookId: String?
    /// 검색 칸 글자(앞뒤 공백 그대로).
    private(set) var searchText = ""
    /// 지금 목록을 부른 검색어(앞뒤 공백을 지움). nil이면 검색하지 않음.
    private var query: String?

    /// 문장 탭 스택. 줄을 누르면 S13을 쌓는다.
    var path: [HighlightRoute] = []

    /// 책 고르기 시트.
    var isBookSheetPresented = false
    /// 시트의 "책 제목 찾기". 받은 목록을 거르기만 한다.
    var bookSearchText = ""

    private var hasAppeared = false
    private var isLoadingMore = false
    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0
    /// 마지막으로 시작한 책 목록 불러오기 번호. 늦게 온 앞 책 목록이 새 결과를 덮지 않게 한다.
    private var booksLoadNumber = 0
    private var firstPageTask: Task<Void, Never>?
    /// 첫 쪽 요청이 돌고 있는지. 그 사이에 줄을 고치면(`apply`) 늦게 온 옛 목록이 고친 줄을 덮으니 다시 부른다.
    private var isLoadingFirstPage = false
    private var searchTask: Task<Void, Never>?

    private let highlightsAPI: any HighlightsAPI
    private let booksAPI: any AllBooksAPI
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone
    private let searchDelay: Duration

    /// - Parameters:
    ///   - bookId: 한 책으로 거른 채 연다. nil이면 모든 책.
    ///   - searchDelay: 입력이 멈추고 검색을 부르기까지.
    init(
        highlightsAPI: any HighlightsAPI,
        booksAPI: any AllBooksAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        searchDelay: Duration = .milliseconds(300)
    ) {
        self.highlightsAPI = highlightsAPI
        self.booksAPI = booksAPI
        self.bookId = bookId
        self.now = now
        self.timeZone = timeZone
        self.searchDelay = searchDelay
    }

    // MARK: 보이는 값

    var rows: [Row] {
        let now = now()
        return highlights.map { highlight in
            Row(
                id: highlight.id,
                text: highlight.text,
                source: Self.sourceText(book: highlight.book, page: highlight.page),
                savedText: RelativeDay.text(for: highlight.savedAt, now: now, timeZone: timeZone)
            )
        }
    }

    /// 머리 줄 왼쪽. 검색 중에는 "검색 결과", 책 목록을 못 받았으면 개수를 뺀다.
    var header: String {
        if query != nil { return String(localized: .mySentencesHeaderSearch) }
        guard let books else { return String(localized: .mySentencesHeaderRecent) }
        let count: Int
        if let bookId {
            count = books.first { $0.id == bookId }?.highlightCount ?? 0
        } else {
            count = Self.total(books)
        }
        return String(localized: .mySentencesHeaderRecentCount(count))
    }

    /// 머리 줄 오른쪽 칩. 모든 책이면 "모든 책", 한 책이면 그 제목.
    var chipTitle: String {
        guard let bookId else { return String(localized: .mySentencesAllBooks) }
        return books?.first { $0.id == bookId }?.title ?? String(localized: .mySentencesAllBooks)
    }

    /// 시트 맨 위 "모든 책"과 합 개수.
    var allBooksOption: BookOption {
        BookOption(
            bookId: nil, title: String(localized: .mySentencesAllBooks),
            countText: String(localized: .mySentencesCount(Self.total(books ?? []))))
    }

    /// 시트의 책들. 문장이 1개 이상인 책만 `GET /books` 순서대로, "책 제목 찾기"로 거른다.
    var bookOptions: [BookOption] {
        let search = bookSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return (books ?? [])
            .filter { $0.highlightCount > 0 }
            .filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) }
            .map {
                BookOption(
                    bookId: $0.id, title: $0.title, countText: String(localized: .mySentencesCount($0.highlightCount)))
            }
    }

    /// 검색창, 정렬 줄, "모든 책"을 그리는지. 다 받은 뒤 문장이 하나도 없고 검색어와 책 거르기도 없을 때만 숨긴다(QA13-10).
    /// 불러오는 중에는 숨기지 않는다. 검색어를 지워 다시 받는 동안 검색창이 떨어졌다 붙지 않게 한다.
    var showsTools: Bool {
        !(phase == .loaded && highlights.isEmpty && query == nil && searchText.isEmpty && bookId == nil)
    }

    /// 첫 쪽이 비었을 때만.
    var emptyState: Message? {
        guard phase == .loaded, highlights.isEmpty, searchError == nil else { return nil }
        if query != nil {
            return Message(
                title: String(localized: .mySentencesEmptySearchTitle),
                detail: String(localized: .mySentencesEmptySearchDetail))
        }
        if bookId != nil {
            return Message(title: String(localized: .mySentencesEmptyBookTitle), detail: nil)
        }
        return Message(title: "아직 남긴 문장이 없어요", detail: String(localized: .mySentencesEmptyAllDetail))
    }

    /// 첫 쪽을 못 받았을 때만.
    var failure: Message? {
        guard phase == .failed else { return nil }
        return Message(title: String(localized: .mySentencesFailedTitle), detail: ErrorText.retryLater)
    }

    static func sourceText(book: HighlightBookLabel?, page: Int?) -> String? {
        guard let book else { return nil }
        guard let page else { return book.title }
        return String(localized: .mySentencesSourceLine(book.title, String(page)))
    }

    private static func total(_ books: [Book]) -> Int {
        books.reduce(0) { $0 + $1.highlightCount }
    }

    // MARK: 불러오기

    /// 처음 보일 때. 탭을 오가도 다시 부르지 않는다.
    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        // 화면의 `.task`가 취소돼도(탭 전환) 받던 것을 끝까지 받는다. 취소를 실패로 보이지 않게.
        await loadFirstPageAndBooks()
    }

    /// 첫 쪽과 책 목록을 함께 다시 받는다. 문장이 새로 생기면 책과 개수도 바뀌기 때문이다.
    private func loadFirstPageAndBooks() async {
        let task = Task {
            async let first: Void = loadFirstPage()
            async let books: Void = loadBooks()
            _ = await (first, books)
        }
        await task.value
    }

    /// 다른 화면이 데이터를 바꿨다(`AppModel.publish`).
    ///
    /// - 문장: 그 줄만 고치거나 빼고(목록 위치를 잃지 않게) 머리 줄 개수와 책 시트를 위해 책 목록을 다시 받는다.
    ///   쪽수가 바뀌었으면 같은 사진의 다른 문장 쪽수도 바뀌므로 첫 쪽부터 다시 받는다.
    /// - 책: 제목이 바뀌었거나 책과 그 문장이 지워졌을 수 있어 첫 쪽과 책 목록을 다시 받는다.
    ///   고른 책이 지워졌으면 첫 쪽이 404가 되어 모든 책으로 돌아간다.
    /// - 해보기: 이 화면에 보이는 것이 없어 받지 않는다.
    func dataDidChange(_ change: DataChange) async {
        switch change {
        case .highlight(let change):
            let pageChanged = apply(change)
            if pageChanged || isLoadingFirstPage {
                await loadFirstPageAndBooks()
            } else {
                await loadBooks()
            }
        case .book:
            await loadFirstPageAndBooks()
        case .action:
            break
        }
    }

    /// 그 줄만 고치거나 뺀다. 쪽수가 바뀌었으면 true.
    @discardableResult
    func apply(_ change: HighlightChange) -> Bool {
        switch change {
        case .edited(let id, let text, let page):
            guard let index = highlights.firstIndex(where: { $0.id == id }) else { return false }
            let pageChanged = highlights[index].page != page
            highlights[index].text = text
            highlights[index].page = page
            return pageChanged
        case .deleted(let id):
            highlights.removeAll { $0.id == id }
            return false
        }
    }

    /// 줄 누르기. 문장 탭 스택에 그 문장의 S13.
    func openHighlight(id: String) {
        path.append(HighlightRoute(highlightId: id))
    }

    /// 불러오지 못함의 "다시 해 보기". 첫 쪽과 책 목록을 다시 받는다.
    func retry() async {
        await loadFirstPageAndBooks()
    }

    /// 당겨서 새로 고침. 지금 조건(책, 검색어)으로 첫 쪽부터, 책 목록도 다시.
    func refresh() async {
        await loadFirstPageAndBooks()
    }

    /// 독서 세션 화면이 닫힌 뒤. 되짚어 보기에서 문장이 생겼을 수 있어 지금 조건으로 첫 쪽과 책 목록을 다시 받는다.
    func sessionDidClose() async {
        await loadFirstPageAndBooks()
    }

    /// 칩을 눌러 책 고르기 시트를 연다. 책 목록을 받지 못했으면 다시 받는다.
    func openBookSheet() async {
        isBookSheetPresented = true
        guard books == nil else { return }
        await loadBooks()
    }

    /// 줄이 보일 때. 마지막 줄이면 다음 쪽을 부른다.
    func rowDidAppear(id: String) async {
        guard id == highlights.last?.id, loadMoreMessage == nil else { return }
        await loadMore()
    }

    /// "더 불러오지 못했어요"의 "다시 해 보기".
    func retryMore() async {
        loadMoreMessage = nil
        await loadMore()
    }

    /// 시트에서 책을 고른다. nil이면 모든 책. 시트를 닫고 첫 쪽부터.
    func selectBook(_ bookId: String?) async {
        isBookSheetPresented = false
        bookSearchText = ""
        self.bookId = bookId
        await loadFirstPage()
    }

    /// 검색 칸 바인딩. 글자를 바로 바꾸고 기다림은 따로 돈다(한글 조합 입력이 되돌려지지 않게).
    func updateSearchText(_ text: String) {
        searchText = text
        Task { await searchTextChanged(text) }
    }

    /// 검색 칸이 바뀔 때. 입력이 `searchDelay` 동안 멈추면 첫 쪽부터 부른다.
    ///
    /// 새 입력이 오면 앞의 기다림을 취소한다(앞 요청은 다음 첫 쪽 불러오기가 취소한다).
    /// 그 검색이 끝나거나 밀려나면 돌아온다.
    func searchTextChanged(_ text: String) async {
        searchText = text
        searchTask?.cancel()
        // 앞 요청을 바로 취소하고, 늦게 온 앞 응답은 버린다.
        firstPageTask?.cancel()
        loadNumber += 1
        let delay = searchDelay
        let task = Task {
            do {
                try await Task.sleep(for: delay)
            } catch {
                return
            }
            // 기다림이 끝난 순간 새 입력이 왔으면 앞 검색어로 부르지 않는다.
            guard !Task.isCancelled else { return }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            query = trimmed.isEmpty ? nil : trimmed
            await loadFirstPage()
        }
        searchTask = task
        await task.value
    }

    /// 앞 첫 쪽 요청을 취소하고 지금 조건으로 다시 부른다. 늦게 온 앞 응답은 버린다.
    ///
    /// 요청은 화면 모델이 가진 Task에서 돈다. 화면의 `.task`·새로 고침이 취소돼도 끝까지 받는다.
    private func loadFirstPage() async {
        firstPageTask?.cancel()
        loadNumber += 1
        // 앞 조건의 다음 쪽 요청이 돌고 있어도 새 목록의 다음 쪽을 막지 않는다(그 응답은 번호로 버린다).
        isLoadingMore = false
        let number = loadNumber
        let bookId = bookId
        let query = query
        if highlights.isEmpty {
            phase = .loading
        }
        isLoadingFirstPage = true
        let task = Task { await loadFirstPageWork(number: number, bookId: bookId, query: query) }
        firstPageTask = task
        await task.value
        if number == loadNumber { isLoadingFirstPage = false }
    }

    private func loadFirstPageWork(number: Int, bookId: String?, query: String?) async {
        do {
            let page = try await highlightsAPI.list(bookId: bookId, query: query, cursor: nil)
            guard number == loadNumber else { return }
            highlights = page.items
            nextCursor = page.nextCursor
            loadMoreMessage = nil
            searchError = nil
            phase = .loaded
        } catch {
            guard number == loadNumber, !Self.isCancellation(error) else { return }
            await firstPageFailed(error, bookId: bookId, query: query)
        }
    }

    private func firstPageFailed(_ error: any Error, bookId: String?, query: String?) async {
        switch error {
        case APIError.server(status: 404, _, _) where bookId != nil:
            // 고른 책이 지워졌다. 모든 책으로 돌아간다.
            self.bookId = nil
            await loadFirstPage()
        case APIError.server(status: 422, _, let message) where query != nil:
            searchError = message
            highlights = []
            nextCursor = nil
            loadMoreMessage = nil
            phase = .loaded
        default:
            highlights = []
            nextCursor = nil
            loadMoreMessage = nil
            searchError = nil
            phase = .failed
        }
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if case APIError.network(.cancelled) = error { return true }
        return false
    }

    private func loadMore() async {
        guard phase == .loaded, !isLoadingMore, let cursor = nextCursor else { return }
        isLoadingMore = true
        let number = loadNumber
        let bookId = bookId
        let query = query
        // 줄이 화면을 벗어나 `.task`가 취소돼도 다음 쪽은 끝까지 받는다.
        await Task { await loadMoreWork(cursor: cursor, number: number, bookId: bookId, query: query) }.value
        if number == loadNumber {
            isLoadingMore = false
        }
    }

    private func loadMoreWork(cursor: String, number: Int, bookId: String?, query: String?) async {
        do {
            let page = try await highlightsAPI.list(bookId: bookId, query: query, cursor: cursor)
            guard number == loadNumber else { return }
            highlights.append(contentsOf: page.items)
            nextCursor = page.nextCursor
        } catch {
            guard number == loadNumber else { return }
            loadMoreMessage = String(localized: .mySentencesLoadMoreFailed)
        }
    }

    /// 책 목록을 `nextCursor`가 null일 때까지 받는다. 실패하면 nil로 두고 개수를 빼고 보인다.
    ///
    /// 화면의 `.task`·새로 고침이 취소돼도 끝까지 받는다. 늦게 온 앞 응답은 번호로 버린다.
    private func loadBooks() async {
        booksLoadNumber += 1
        let number = booksLoadNumber
        let result = await Task { await fetchAllBooks() }.value
        guard number == booksLoadNumber else { return }
        books = result
    }

    private func fetchAllBooks() async -> [Book]? {
        var all: [Book] = []
        var cursor: String?
        do {
            repeat {
                let page = try await booksAPI.allBooks(cursor: cursor)
                all.append(contentsOf: page.items)
                cursor = page.nextCursor
            } while cursor != nil
            return all
        } catch {
            return nil
        }
    }
}

/// 문장 목록 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoHighlightsAPI: HighlightsAPI {
    func list(bookId: String?, query: String?, cursor: String?) async throws -> HighlightPage {
        throw APIError.unexpected(status: 0)
    }
}

/// 전체 책 목록 API가 없는 자리.
struct NoAllBooksAPI: AllBooksAPI {
    func allBooks(cursor: String?) async throws -> BookPage {
        throw APIError.unexpected(status: 0)
    }
}
