import APIClient
import DesignSystem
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
        /// 감상 요약(울림 점과 이름, 감정 칩). 감상이 없으면 nil.
        var feeling: FeelingLine.Content? = nil
        /// 쇼츠 장 아래 줄의 책. 책이 지워졌으면 nil.
        var bookTitle: String? = nil
        var bookId: String? = nil
        var coverURL: URL? = nil
        var page: Int? = nil
        /// 쇼츠 장과 목록 카드에서 문장 아래에 보이는 한 줄 감상. 없으면 nil.
        var feelingNote: String? = nil
        /// 쇼츠 장 바탕과 표지 색. 책마다 늘 같다.
        var paletteIndex: Int { bookId.map { BookCoverPalette.index(for: $0) } ?? 0 }

        /// 출처 줄 위 줄("책, 27쪽"). 화면은 출처와 날짜를 따로 그린다(QA13-08).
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
        /// 줄 앞 작은 표지에 덮을 표지 그림 주소. 없으면 색 표지.
        var coverURL: URL?
        /// 줄 앞 작은 표지 색. 책마다 늘 같다("모든 책"은 표지 없음).
        var paletteIndex: Int { bookId.map { BookCoverPalette.index(for: $0) } ?? 0 }

        var id: String { bookId ?? "" }
    }

    private(set) var phase: Phase = .loading
    /// 받은 문장의 ID, 받은 순서(최근 순). 본문은 `DataStore`에서 읽는다.
    private var highlightIds: [String] = [] {
        didSet { numberBatches(old: oldValue) }
    }
    /// 문장 ID마다 받은 쪽 번호. 섞어서 볼 때 쪽 안에서만 섞어, 다음 쪽이 와도 앞에서 보던 순서가 그대로다.
    private var batchOf: [String: Int] = [:]
    /// 받은 문장 중 `DataStore`에 남은 것. 다른 화면이 지우면 바로 빠지고, 고치면 바로 바뀐다.
    private var highlights: [Highlight] { highlightIds.compactMap { store.highlight(id: $0) } }
    private var nextCursor: String?
    /// 끝까지 받은 책 목록. 받지 못했으면 nil. 값은 `DataStore`에서 읽어, 책 상세에서 고치거나 지우면 바로 바뀐다.
    private var books: [Book]? { bookIds?.compactMap { store.book(id: $0) } }
    /// 끝까지 받은 책의 ID, `GET /books` 순서.
    private var bookIds: [String]?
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
    /// 마지막으로 불러올 때의 `DataStore` 쪽수 번호와 문장 수 번호. 다시 보일 때 바뀌었으면 다시 받는다.
    private var pageVersionAtLoad = 0
    private var countVersionAtLoad = 0
    /// 다음 쪽을 받는 중. 끝 줄 자리에 작은 돌림표(SEO-231).
    private(set) var isLoadingMore = false
    /// 마지막으로 시작한 첫 쪽 불러오기 번호. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0
    /// 마지막으로 시작한 책 목록 불러오기 번호. 늦게 온 앞 책 목록이 새 결과를 덮지 않게 한다.
    private var booksLoadNumber = 0
    private var firstPageTask: Task<Void, Never>?
    /// 첫 쪽 요청이 돌고 있는지. 그 사이에 줄을 고치면(`apply`) 늦게 온 옛 목록이 고친 줄을 덮으니 다시 부른다.
    private var isLoadingFirstPage = false
    private var searchTask: Task<Void, Never>?

    /// 섞어서 보기. 끄면 최근 순.
    private(set) var isShuffled: Bool
    /// 섞는 순서의 씨. 화면을 만들 때 한 번 정해, 다시 그려도 순서가 그대로다.
    private let shuffleSeed: UInt64
    /// 문장 탭으로 열었는지(처음 거른 책이 없음).
    private let isTab: Bool
    private let preferences: UserDefaults

    static let shuffledKey = "mySentences.shuffled"
    /// 마지막으로 본 쇼츠 장의 책 색 번호. 다음에 탭을 열 때 불러오는 중 바탕으로 쓴다.
    static let lastPaletteKey = "mySentences.lastPaletteIndex"

    /// 문장 탭 불러오는 중 바탕의 책 색 번호. 마지막으로 본 장의 색, 없으면 책 없는 장과 같은 0.
    private(set) var loadingPaletteIndex: Int
    /// 책 거르기·순서·검색어를 사람이 바꾼 횟수. 바뀌면 쇼츠가 첫 장부터, 다시 받기만 했으면 보던 장 그대로.
    private(set) var listResetNumber = 0

    private let store: DataStore
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone
    private let searchDelay: Duration

    /// - Parameters:
    ///   - bookId: 한 책으로 거른 채 연다. nil이면 모든 책.
    ///   - searchDelay: 입력이 멈추고 검색을 부르기까지.
    ///   - preferences: 섞기를 남기는 곳.
    ///   - shuffleSeed: 섞는 순서의 씨.
    init(
        store: DataStore,
        bookId: String? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        searchDelay: Duration = .milliseconds(300),
        preferences: UserDefaults = .standard,
        shuffleSeed: UInt64 = .random(in: 1...UInt64.max)
    ) {
        self.store = store
        self.bookId = bookId
        self.isTab = bookId == nil
        self.preferences = preferences
        self.shuffleSeed = shuffleSeed
        self.isShuffled = preferences.bool(forKey: Self.shuffledKey)
        self.now = now
        self.timeZone = timeZone
        self.searchDelay = searchDelay
        self.loadingPaletteIndex = Self.savedPaletteIndex(preferences)
        // 앱이 켜진 뒤 미리 받은 첫 쪽이 있으면 불러오는 중 없이 쇼츠로 연다. 보일 때 조용히 다시 받는다.
        if bookId == nil, let prefetched = store.prefetchedHighlightPage {
            highlightIds = prefetched.ids
            nextCursor = prefetched.nextCursor
            phase = .loaded
        }
    }

    /// 남긴 마지막 장 책 색 번호. 없으면 0.
    static func savedPaletteIndex(_ preferences: UserDefaults) -> Int {
        preferences.object(forKey: lastPaletteKey) as? Int ?? 0
    }

    /// 쇼츠에서 보는 장이 바뀔 때. 그 장의 책 색을 남긴다.
    func rememberPage(paletteIndex: Int) {
        guard paletteIndex != Self.savedPaletteIndex(preferences) else { return }
        preferences.set(paletteIndex, forKey: Self.lastPaletteKey)
    }

    /// 문장 탭을 불러오는 중. 쇼츠와 같은 전체 화면 책 색 장에 돌림표만 둔다(큰 제목과 윗줄 없음).
    var showsShortsLoading: Bool { isTab && phase == .loading }

    // MARK: 보이는 값

    var rows: [Row] {
        let now = now()
        return highlights.map { highlight in
            Row(
                id: highlight.id,
                text: highlight.text,
                source: Self.sourceText(book: highlight.book, page: highlight.page),
                savedText: RelativeDay.text(for: highlight.savedAt, now: now, timeZone: timeZone),
                feeling: Self.feeling(highlight.feeling),
                bookTitle: highlight.book?.title,
                bookId: highlight.book?.id,
                coverURL: highlight.book.flatMap { store.book(id: $0.id)?.coverUrl },
                page: highlight.page,
                feelingNote: Self.note(highlight.feelingNote)
            )
        }
    }

    /// 보이는 순서. 섞어서 보면 문장 ID와 씨로 정한 순서라 다시 그려도 그대로다.
    /// 받은 쪽 안에서만 섞어, 다음 쪽을 받아도 앞에서 보던 장이 자리를 옮기지 않는다.
    var displayedRows: [Row] {
        let rows = rows
        guard isShuffled else { return rows }
        return rows.sorted { first, second in
            let firstBatch = batchOf[first.id] ?? 0
            let secondBatch = batchOf[second.id] ?? 0
            if firstBatch != secondBatch { return firstBatch < secondBatch }
            return Self.mix(first.id, shuffleSeed) < Self.mix(second.id, shuffleSeed)
        }
    }

    /// 뒤에 이어 붙였으면 새 ID에만 다음 쪽 번호를, 아니면(첫 쪽을 새로 받음) 모두 0번 쪽으로 둔다.
    private func numberBatches(old: [String]) {
        if highlightIds.count > old.count, Array(highlightIds.prefix(old.count)) == old, !old.isEmpty {
            let next = (batchOf.values.max() ?? 0) + 1
            for id in highlightIds.dropFirst(old.count) { batchOf[id] = next }
        } else {
            batchOf = Dictionary(highlightIds.map { ($0, 0) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// 쇼츠를 그리는지. 문장 탭은 늘 쇼츠이고(목록은 모아 보기 시트), 한 책으로 연 것은 목록이다.
    /// 불러오는 중과 실패, 문장이 하나도 없을 때는 쇼츠가 아니다(큰 제목과 그 상태 화면).
    var showsShorts: Bool { isTab && phase == .loaded && showsTools }

    /// 순서 메뉴 이름. "최근 순" 또는 "섞어서".
    var orderMenuTitle: String {
        isShuffled ? String(localized: .mySentencesOrderShuffled) : String(localized: .mySentencesOrderRecent)
    }

    /// 순서 메뉴는 문장 탭(모아 보기)에만. 한 책으로 연 목록은 그 자리에 책 고르기.
    var showsOrderMenu: Bool { isTab }

    func setShuffled(_ shuffled: Bool) {
        guard shuffled != isShuffled else { return }
        listResetNumber += 1
        // 순서가 바뀌면 줄이 제자리로 움직인다.
        DSMotion.perform { isShuffled = shuffled }
        preferences.set(shuffled, forKey: Self.shuffledKey)
    }

    /// 검색창을 닫는다. 검색어도 비운다.
    func closeSearch() {
        if !searchText.isEmpty { updateSearchText("") }
    }

    /// 검색 결과를 보이는 중인지. 목록 머리 아래 "검색 결과" 소제목을 둔다.
    var isShowingSearchResults: Bool { query != nil }

    /// FNV-1a. 같은 ID와 씨면 늘 같은 값.
    static func mix(_ id: String, _ seed: UInt64) -> UInt64 {
        var hash = seed
        for byte in id.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return hash
    }

    private static func note(_ text: String?) -> String? {
        let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 목록 줄의 울림 별. 울림이 없으면 nil. 감정은 보이지 않는다.
    static func feeling(_ brief: HighlightFeelingBrief?) -> FeelingLine.Content? {
        guard let brief else { return nil }
        let levels = FeelingCopy.levels
        let levelName = brief.rating.flatMap { levels.indices.contains($0 - 1) ? levels[$0 - 1].name : nil }
        let content = FeelingLine.Content(rating: brief.rating, levelName: levelName)
        return content.isEmpty ? nil : content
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

    /// 목록 머리의 개수("21개"). 책 목록을 못 받았거나 검색 중이면 없다.
    var countText: String? {
        guard query == nil, let books else { return nil }
        let count = bookId.map { id in books.first { $0.id == id }?.highlightCount ?? 0 } ?? Self.total(books)
        return String(localized: .mySentencesCount(count))
    }

    /// 책 거르기 칩(쇼츠 위 한 줄 왼쪽). 모든 책이면 "모든 책", 한 책이면 그 제목.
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
                    bookId: $0.id, title: $0.title, countText: String(localized: .mySentencesCount($0.highlightCount)),
                    coverURL: $0.coverUrl)
            }
    }

    /// 시트 "책 제목 찾기"로 거른 책이 하나도 없을 때 한 줄. 검색어가 없거나 책이 있으면 nil(SEO-231).
    var bookSearchEmptyText: String? {
        let search = bookSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
        // 책 목록을 아직 못 받았으면 "찾는 책이 없어요"가 아니다.
        guard !search.isEmpty, books != nil, bookOptions.isEmpty else { return nil }
        return String(localized: .mySentencesBookFilterSearchEmpty)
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
        return Message(
            title: String(localized: .mySentencesEmptyTitle), detail: String(localized: .mySentencesEmptyAllDetail))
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

    /// 보일 때. 탭을 오가도 다시 부르지 않는다.
    /// 다만 다른 화면에서 쪽수를 고쳤으면(같은 사진의 다른 문장도 바뀜) 첫 쪽과 책 목록을, 문장을 지워 책별 문장 수가
    /// 오래됐으면 책 목록을 다시 받는다. 문장 글과 지움은 `DataStore`에서 읽어 이미 새 값이다(ADR 0038).
    func onAppear() async {
        let pageChanged = store.highlightPageVersion != pageVersionAtLoad
        let countsChanged = store.highlightCountVersion != countVersionAtLoad
        // 고른 책을 다른 화면에서 지웠으면 모든 책으로 돌아간다.
        let filteredBookDeleted = bookId.map { store.isBookDeleted(id: $0) } ?? false
        guard !hasAppeared || pageChanged || countsChanged || filteredBookDeleted else { return }
        let isFirst = !hasAppeared
        hasAppeared = true
        pageVersionAtLoad = store.highlightPageVersion
        countVersionAtLoad = store.highlightCountVersion
        if filteredBookDeleted { bookId = nil }
        // 화면의 `.task`가 취소돼도(탭 전환) 받던 것을 끝까지 받는다. 취소를 실패로 보이지 않게.
        if isFirst || pageChanged || filteredBookDeleted {
            await loadFirstPageAndBooks()
        } else {
            await loadBooks()
        }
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

    /// 윗줄 오른쪽 설정 버튼. 이 탭 경로에 서재와 같은 설정(S17)을 넣는다(SEO-252).
    func openSettings() {
        path.append(.settings)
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
        guard bookIds == nil else { return }
        await loadBooks()
    }

    /// 줄이 보일 때. 마지막 줄이면 다음 쪽을 부른다.
    func rowDidAppear(id: String) async {
        guard id == highlights.last?.id, loadMoreMessage == nil else { return }
        await loadMore()
    }

    /// "더 불러오지 못했어요"의 "다시 해 보기".
    func retryMore() async {
        DSMotion.perform { loadMoreMessage = nil }
        await loadMore()
    }

    /// 시트에서 책을 고른다. nil이면 모든 책. 시트를 닫고 첫 쪽부터.
    func selectBook(_ bookId: String?) async {
        isBookSheetPresented = false
        bookSearchText = ""
        self.bookId = bookId
        listResetNumber += 1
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
            let newQuery = trimmed.isEmpty ? nil : trimmed
            if newQuery != query { listResetNumber += 1 }
            query = newQuery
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
        // 불러오는 중은 처음 받을 때(또는 실패 뒤 다시)만. 받아 둔 목록이나 빈 상태는 다시 받는 동안 그대로 둔다.
        if highlights.isEmpty, phase != .loaded {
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
            let page = try await store.loadHighlights(bookId: bookId, query: query, cursor: nil)
            guard number == loadNumber else { return }
            // 검색, 책 거르기, 새로 고침의 결과로 줄과 빈 상태가 바뀌면 한 번에 움직인다.
            DSMotion.perform {
                highlightIds = page.items.map(\.id)
                nextCursor = page.nextCursor
                loadMoreMessage = nil
                searchError = nil
                phase = .loaded
            }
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
        case APIError.server(status: 422, _, _) where query != nil:
            // 검색어를 받지 못했다. 단계는 그대로라 실패 줄과 비는 목록을 한 번에 움직인다.
            DSMotion.perform {
                searchError = ErrorText.message(for: error)
                highlightIds = []
                nextCursor = nil
                loadMoreMessage = nil
                phase = .loaded
            }
        default:
            highlightIds = []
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
        // 아래 돌림표·실패 줄과 붙는 줄이 튀지 않게 한다.
        DSMotion.perform { isLoadingMore = true }
        let number = loadNumber
        let bookId = bookId
        let query = query
        // 줄이 화면을 벗어나 `.task`가 취소돼도 다음 쪽은 끝까지 받는다.
        await Task { await loadMoreWork(cursor: cursor, number: number, bookId: bookId, query: query) }.value
        if number == loadNumber {
            DSMotion.perform { isLoadingMore = false }
        }
    }

    private func loadMoreWork(cursor: String, number: Int, bookId: String?, query: String?) async {
        do {
            let page = try await store.loadHighlights(bookId: bookId, query: query, cursor: cursor)
            guard number == loadNumber else { return }
            DSMotion.perform {
                highlightIds.append(contentsOf: page.items.map(\.id))
                nextCursor = page.nextCursor
            }
        } catch {
            guard number == loadNumber else { return }
            DSMotion.perform { loadMoreMessage = String(localized: .mySentencesLoadMoreFailed) }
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
        // 책 목록이 오면 개수와 책 고르기가 흐려지며 바뀐다.
        DSMotion.perform { bookIds = result }
    }

    private func fetchAllBooks() async -> [String]? {
        var all: [String] = []
        var cursor: String?
        do {
            repeat {
                let page = try await store.loadAllBooks(cursor: cursor)
                all.append(contentsOf: page.items.map(\.id))
                cursor = page.nextCursor
            } while cursor != nil
            return all
        } catch {
            return nil
        }
    }
}
