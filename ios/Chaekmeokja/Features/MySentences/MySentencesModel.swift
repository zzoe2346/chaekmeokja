import APIClient
import Foundation
import Observation

/// 내 문장(S12) 화면 모델. 모양은 `v2-MySentences`, `v2-MySentencesEmpty`, `v2-LoadError` 보드.
@MainActor
@Observable
final class MySentencesModel {
    enum Phase: Equatable {
        case loading
        case loaded
        case failed
    }

    /// 목록 줄 하나.
    struct Row: Equatable, Identifiable {
        let id: String
        let text: String
        /// "책 제목, 132쪽", 쪽수가 없으면 "책 제목", 책이 없으면 nil.
        let source: String?
        let savedText: String
    }

    /// 빈 상태와 불러오지 못함의 문구.
    struct Message: Equatable {
        let title: String
        let detail: String?
    }

    private(set) var phase: Phase = .loading
    /// 받은 문장, 받은 순서(최근 순).
    private var highlights: [Highlight] = []
    private var nextCursor: String?
    /// 끝까지 받은 책 목록. 받지 못했으면 nil.
    private var books: [Book]?
    /// 다음 쪽을 못 받았으면 "더 불러오지 못했어요".
    private(set) var loadMoreMessage: String?

    /// 지금 거르는 책. nil이면 모든 책.
    private(set) var bookId: String?

    private var hasAppeared = false
    private var isLoadingMore = false
    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let highlightsAPI: any HighlightsAPI
    private let booksAPI: any AllBooksAPI
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// - Parameter bookId: 한 책으로 거른 채 연다. nil이면 모든 책.
    init(
        highlightsAPI: any HighlightsAPI,
        booksAPI: any AllBooksAPI,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.highlightsAPI = highlightsAPI
        self.booksAPI = booksAPI
        self.bookId = bookId
        self.now = now
        self.timeZone = timeZone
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

    /// 머리 줄 왼쪽. 책 목록을 못 받았으면 개수를 뺀다.
    var header: String {
        guard let books else { return "최근에 남긴 순" }
        let count: Int
        if let bookId {
            count = books.first { $0.id == bookId }?.highlightCount ?? 0
        } else {
            count = books.reduce(0) { $0 + $1.highlightCount }
        }
        return "최근에 남긴 순, \(count)개"
    }

    /// 첫 쪽이 비었을 때만.
    var emptyState: Message? {
        guard phase == .loaded, highlights.isEmpty else { return nil }
        if bookId != nil {
            return Message(title: "이 책에 남긴 문장이 없어요", detail: nil)
        }
        return Message(title: "아직 남긴 문장이 없어요", detail: "독서를 하며 표시한 쪽을 찍으면 여기에 모여요")
    }

    /// 첫 쪽을 못 받았을 때만.
    var failure: Message? {
        guard phase == .failed else { return nil }
        return Message(title: "문장을 불러오지 못했어요", detail: "잠시 뒤에 다시 해 주세요")
    }

    static func sourceText(book: HighlightBookLabel?, page: Int?) -> String? {
        guard let book else { return nil }
        guard let page else { return book.title }
        return "\(book.title), \(page)쪽"
    }

    // MARK: 불러오기

    /// 처음 보일 때. 탭을 오가도 다시 부르지 않는다.
    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        // 화면의 `.task`가 취소돼도(탭 전환) 받던 것을 끝까지 받는다. 취소를 실패로 보이지 않게.
        let task = Task {
            async let first: Void = loadFirstPageWork()
            async let books: Void = loadBooks()
            _ = await (first, books)
        }
        await task.value
    }

    /// 불러오지 못함의 "다시 해 보기".
    func retry() async {
        await loadFirstPage()
    }

    /// 당겨서 새로 고침. 지금 조건으로 첫 쪽부터.
    func refresh() async {
        await loadFirstPage()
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

    /// 화면의 `.task`·새로 고침이 취소돼도 요청은 끝까지 받는다(취소를 실패로 보이지 않게).
    private func loadFirstPage() async {
        await Task { await loadFirstPageWork() }.value
    }

    private func loadFirstPageWork() async {
        loadNumber += 1
        let number = loadNumber
        if highlights.isEmpty {
            phase = .loading
        }
        do {
            let page = try await highlightsAPI.list(bookId: bookId, query: nil, cursor: nil)
            guard number == loadNumber else { return }
            highlights = page.items
            nextCursor = page.nextCursor
            loadMoreMessage = nil
            phase = .loaded
        } catch {
            guard number == loadNumber else { return }
            highlights = []
            nextCursor = nil
            loadMoreMessage = nil
            phase = .failed
        }
    }

    private func loadMore() async {
        guard phase == .loaded, !isLoadingMore, let cursor = nextCursor else { return }
        isLoadingMore = true
        let number = loadNumber
        // 줄이 화면을 벗어나 `.task`가 취소돼도 다음 쪽은 끝까지 받는다.
        await Task { await loadMoreWork(cursor: cursor, number: number) }.value
        isLoadingMore = false
    }

    private func loadMoreWork(cursor: String, number: Int) async {
        do {
            let page = try await highlightsAPI.list(bookId: bookId, query: nil, cursor: cursor)
            guard number == loadNumber else { return }
            highlights.append(contentsOf: page.items)
            nextCursor = page.nextCursor
        } catch {
            guard number == loadNumber else { return }
            loadMoreMessage = "더 불러오지 못했어요"
        }
    }

    /// 책 목록을 `nextCursor`가 null일 때까지 받는다. 실패하면 nil로 두고 개수를 빼고 보인다.
    private func loadBooks() async {
        var all: [Book] = []
        var cursor: String?
        do {
            repeat {
                let page = try await booksAPI.allBooks(cursor: cursor)
                all.append(contentsOf: page.items)
                cursor = page.nextCursor
            } while cursor != nil
            books = all
        } catch {
            books = nil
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
