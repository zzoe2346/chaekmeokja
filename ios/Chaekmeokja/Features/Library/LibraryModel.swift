import APIClient
import DesignSystem
import Foundation
import Observation

@MainActor
@Observable
final class LibraryModel {
    typealias Phase = LoadPhase

    private(set) var phase: Phase = .loading
    private var shelf: Shelf?
    private(set) var isOffline = false
    private var isPendingExpanded = false
    private var hasAppeared = false
    private var highlightCountVersionAtLoad = 0
    private var latestLoadNumber = 0

    private let libraryAPI: any LibraryAPI
    private let cache: LibraryCache
    private let userID: String
    private let isSignedIn: @MainActor () -> Bool
    private let bookAddAPI: any BookAddAPI
    private let openReviewCard: @MainActor (String, String?) -> Void
    private let bookTitleMaxLength: Int?
    private let bookAuthorMaxLength: Int?
    private let sessionStartAPI: any SessionStartAPI
    private let presentSession: @MainActor (SessionRoute) -> Void
    private let isCovered: @MainActor () -> Bool
    private let guideStore: GuideStore

    var isGuidePresented = false
    private(set) var guideOpensFirstTime = false
    private(set) var guideHintCount = 0

    private let store: DataStore

    var path: [HighlightRoute] = []

    var isBookAddPresented = false
    private(set) var bookAdd: BookAddModel?
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    private var isBookPickerOnScreen = false
    private var sessionToPresentAfterSheet: SessionRoute?
    private var isBookAddOnScreen = false
    private(set) var firstBook = BookAddModel(bookAddAPI: NoBookAddAPI(), titleMaxLength: nil, authorMaxLength: nil)

    var allReadingBooks: [Book]? { allReadingBookIds?.compactMap { store.book(id: $0) } }
    var finishedBooks: [Book] { finishedBookIds.compactMap { store.book(id: $0) } }
    private var allReadingBookIds: [String]?
    private var finishedBookIds: [String] = []
    private(set) var isFinishedExpanded = false
    private(set) var showsAllReadingBooks = false
    private var finishedNextCursor: String?
    private var isLoadingReading = false
    private var isLoadingFinished = false
    private(set) var isLoadingMoreFinished = false
    private var latestFinishedLoadNumber = 0

    init(
        libraryAPI: any LibraryAPI,
        cache: LibraryCache,
        userID: String,
        isSignedIn: @escaping @MainActor () -> Bool = { true },
        bookAddAPI: any BookAddAPI = NoBookAddAPI(),
        bookTitleMaxLength: Int? = nil,
        bookAuthorMaxLength: Int? = nil,
        openReviewCard: @escaping @MainActor (String, String?) -> Void = { _, _ in },
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        presentSession: @escaping @MainActor (SessionRoute) -> Void = { _ in },
        isCovered: @escaping @MainActor () -> Bool = { false },
        guideStore: GuideStore = GuideStore(defaults: .standard),
        store: DataStore
    ) {
        self.store = store
        self.isCovered = isCovered
        self.guideStore = guideStore
        self.sessionStartAPI = sessionStartAPI
        self.presentSession = presentSession
        self.libraryAPI = libraryAPI
        self.cache = cache
        self.userID = userID
        self.isSignedIn = isSignedIn
        self.bookAddAPI = bookAddAPI
        self.bookTitleMaxLength = bookTitleMaxLength
        self.bookAuthorMaxLength = bookAuthorMaxLength
        self.openReviewCard = openReviewCard
        self.firstBook = makeFirstBook()
    }

    // MARK: 불러오기

    func onAppear() async {
        // 책별 문장 수는 서버가 세므로 앱이 고치지 않고 다시 받는다(ADR 0038).
        guard !hasAppeared || store.highlightCountVersion != highlightCountVersionAtLoad else { return }
        hasAppeared = true
        highlightCountVersionAtLoad = store.highlightCountVersion
        presentGuideIfFirstTime()
        await load()
    }

    // MARK: 사용자 가이드

    func openGuide() {
        guideOpensFirstTime = false
        isGuidePresented = true
    }

    func guideDidDismiss() {
        if guideOpensFirstTime { guideHintCount += 1 }
        guideOpensFirstTime = false
    }

    func presentGuideIfFirstTime() {
        guard !guideStore.hasSeenGuide, !isCovered(), !isBookPickerPresented, !isBookAddPresented else { return }
        guideStore.markSeen()
        guideOpensFirstTime = true
        isGuidePresented = true
    }

    func bookDidChange() {
        hasAppeared = false
    }

    func refresh() async { await load() }

    func openTodayReview() {
        guard let todayReview else { return }
        openReviewCard(todayReview.highlight.id, todayReview.reviewId)
    }

    func openRecentHighlight(id: String) {
        path.append(HighlightRoute(highlightId: id))
    }

    func openSettings() {
        path.append(.settings)
    }

    func openBook(id: String) {
        path.append(.book(id))
    }

    func sceneBecameActive() async { await load() }

    func sessionDidClose() async { await load() }

    func retry() async { await load() }

    private func load() async {
        latestLoadNumber += 1
        let requestNumber = latestLoadNumber
        let storeNumber = store.nextRequestNumber()
        if shelf == nil {
            phase = .loading
        }
        let result: Result<Library, any Error>
        do {
            result = .success(try await libraryAPI.library())
        } catch {
            result = .failure(error)
        }
        guard requestNumber == latestLoadNumber else { return }
        if Task.isCancelled, case .failure = result {
            // SwiftUI는 탭을 옮기면 `.task`를 취소한다. 실패가 아니라 다음에 보일 때 다시 부른다.
            if shelf == nil { hasAppeared = false }
            return
        }
        switch result {
        case .success(let fresh):
            store.putLibrary(fresh, number: storeNumber)
            shelf = Shelf(fresh)
            allReadingBookIds = nil
            showsAllReadingBooks = false
            if isFinishedExpanded {
                Task { await loadFirstFinishedPage() }
            } else {
                finishedBookIds = []
                finishedNextCursor = nil
            }
            isOffline = false
            phase = .loaded
            if !userID.isEmpty, isSignedIn() {
                cache.save(fresh, userID: userID)
            }
            if let openSession = fresh.openSession {
                presentSession(.reading(sessionId: openSession.id))
            }
        case .failure(APIError.network):
            if shelf == nil, !userID.isEmpty, let cached = cache.load(userID: userID) {
                store.fillLibraryFromCache(cached)
                shelf = Shelf(cached)
            }
            isOffline = shelf != nil
            phase = shelf == nil ? .failed : .loaded
        case .failure:
            isOffline = false
            phase = shelf == nil ? .failed : .loaded
        }
    }

    // MARK: 상태

    var offlineBanner: String? {
        isOffline ? ErrorText.offlineShowingCache : nil
    }

    var canStartReading: Bool { phase == .loaded && !isOffline }

    var startReadingHint: String? {
        if let startFailure { return startFailure }
        return isOffline ? String(localized: .libraryStartOfflineHint) : nil
    }

    private(set) var startFailure: String?

    // MARK: 칸

    var visiblePending: [Library.Pending] {
        let pending = shelf?.pending ?? []
        return isPendingExpanded ? pending : Array(pending.prefix(2))
    }

    var morePendingText: String? {
        let count = shelf?.pending.count ?? 0
        guard !isPendingExpanded, count > 2 else { return nil }
        return String(localized: .libraryPendingMore(count - 2))
    }

    func expandPending() {
        DSMotion.perform { isPendingExpanded = true }
    }

    var showsCollapsePending: Bool {
        isPendingExpanded && (shelf?.pending.count ?? 0) > 2
    }

    func collapsePending() {
        DSMotion.perform { isPendingExpanded = false }
    }

    func titleText(for item: Library.Pending) -> String {
        switch item.kind {
        case .review: String(localized: .libraryPendingReview)
        case .action: String(localized: .libraryPendingAction)
        case .unknown: String(localized: .libraryPendingContinue)
        }
    }

    func chipText(for item: Library.Pending) -> String {
        switch item.kind {
        case .review:
            if let remaining = item.remainingPhotoCount, remaining > 0 {
                String(localized: .libraryPendingRemaining(remaining))
            } else {
                String(localized: .libraryPendingFinishOnly)
            }
        case .action: String(localized: .libraryPendingSuggestions(item.suggestionCount ?? 0))
        case .unknown: ""
        }
    }

    func chipTone(for item: Library.Pending) -> StatusChip.Tone {
        guard item.kind == .review else { return .brand }
        if let remaining = item.remainingPhotoCount, remaining > 0 { return .brand }
        return .warn
    }

    var readingBooks: [Library.ReadingBook] {
        (shelf?.readingBookIds ?? []).compactMap { store.libraryBook(id: $0) }
    }

    struct CoverBook: Equatable, Identifiable {
        let id: String
        let title: String
        let captionText: String
        let paletteIndex: Int
        let highlightCount: Int
    }

    enum CoverLayout: Equatable {
        case carousel
        case list
    }

    static func coverLayout(isAccessibilitySize: Bool) -> CoverLayout {
        isAccessibilitySize ? .list : .carousel
    }

    var coverBooks: [CoverBook] {
        var books = readingBooks.map { (id: $0.id, title: $0.title, count: $0.highlightCount) }
        if showsAllReadingBooks, let all = allReadingBooks {
            var shownIds = Set(books.map(\.id))
            for book in all where shownIds.insert(book.id).inserted {
                books.append((id: book.id, title: book.title, count: book.highlightCount))
            }
        }
        return books.map {
            CoverBook(
                id: $0.id, title: $0.title, captionText: String(localized: .libraryHighlightCount($0.count)),
                paletteIndex: BookCoverPalette.index(for: $0.id), highlightCount: $0.count)
        }
    }

    var showsAllReadingButton: Bool { allReadingBooksText != nil }

    var allReadingBooksText: String? {
        guard let shelf, !showsAllReadingBooks, shelf.readingBookTotal > shelf.readingBookIds.count else {
            return nil
        }
        return String(localized: .libraryReadingMore(shelf.readingBookTotal - shelf.readingBookIds.count))
    }

    func hideAllReadingBooks() {
        DSMotion.perform { showsAllReadingBooks = false }
    }

    func showAllReadingBooks() async {
        if allReadingBookIds != nil {
            DSMotion.perform { showsAllReadingBooks = true }
            return
        }
        guard !isLoadingReading else { return }
        isLoadingReading = true
        defer { isLoadingReading = false }
        var ids: [String] = []
        var cursor: String?
        var visitedCursors: Set<String> = []
        repeat {
            guard let page = try? await store.loadBooks(status: .reading, cursor: cursor, limit: nil) else { return }
            ids += page.items.map(\.id)
            cursor = page.nextCursor
            if let next = cursor, !visitedCursors.insert(next).inserted { break }
        } while cursor != nil
        DSMotion.perform {
            allReadingBookIds = ids
            showsAllReadingBooks = true
        }
    }

    func expandFinishedBooks() async {
        DSMotion.perform { isFinishedExpanded = true }
        guard finishedBookIds.isEmpty else { return }
        await loadFirstFinishedPage()
    }

    private func loadFirstFinishedPage() async {
        latestFinishedLoadNumber += 1
        let number = latestFinishedLoadNumber
        isLoadingFinished = true
        isLoadingMoreFinished = false
        defer { if number == latestFinishedLoadNumber { isLoadingFinished = false } }
        guard let page = try? await store.loadBooks(status: .finished, cursor: nil, limit: Self.serverDefaultPageLimit),
            number == latestFinishedLoadNumber
        else { return }
        let ids = page.items.map(\.id)
        if ids != finishedBookIds {
            DSMotion.perform { finishedBookIds = ids }
        }
        finishedNextCursor = page.nextCursor
    }

    func collapseFinishedBooks() {
        DSMotion.perform { isFinishedExpanded = false }
    }

    func loadMoreFinishedBooks() async {
        guard !isLoadingFinished, let cursor = finishedNextCursor else { return }
        let number = latestFinishedLoadNumber
        isLoadingFinished = true
        isLoadingMoreFinished = true
        defer {
            if number == latestFinishedLoadNumber {
                isLoadingFinished = false
                isLoadingMoreFinished = false
            }
        }
        guard
            let page = try? await store.loadBooks(
                status: .finished, cursor: cursor, limit: Self.serverDefaultPageLimit),
            number == latestFinishedLoadNumber
        else {
            return
        }
        let loadedIds = Set(finishedBookIds)
        finishedBookIds += page.items.map(\.id).filter { !loadedIds.contains($0) }
        finishedNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    func startReading() {
        guard canStartReading, let shelf else { return }
        startFailure = nil
        if shelf.readingBookTotal == 0, shelf.finishedBookCount == 0 {
            openBookAdd(mode: .addAndStart)
            return
        }
        bookPicker = BookPickerModel(
            store: store,
            sessionStartAPI: sessionStartAPI,
            finishedBookCount: shelf.finishedBookCount,
            onStarted: { [weak self] id in self?.sessionStarted(id: id) },
            makeBookAdd: { [weak self] in self?.makePickerBookAdd() }
        )
        isBookPickerPresented = true
        isBookPickerOnScreen = true
    }

    func addBookFromShelf() {
        guard !isBookAddPresented else { return }
        openBookAdd(mode: .add)
    }

    private func openBookAdd(mode: BookAddModel.Mode) {
        bookAdd = BookAddModel(
            bookAddAPI: bookAddAPI,
            titleMaxLength: bookTitleMaxLength,
            authorMaxLength: bookAuthorMaxLength,
            onAdded: { [weak self] in self?.bookAdded() },
            onOpenBook: { [weak self] id in self?.openDuplicateBook(id: id) },
            mode: mode,
            sessionStartAPI: sessionStartAPI,
            onStarted: { [weak self] id in self?.bookAddStarted(id: id) },
            onStartFailed: { [weak self] text in self?.startFailure = text }
        )
        isBookAddPresented = true
        isBookAddOnScreen = true
    }

    private func sessionStarted(id: String) {
        sessionToPresentAfterSheet = .reading(sessionId: id)
        isBookPickerPresented = false
    }

    private func bookAddStarted(id: String) {
        guard isBookAddOnScreen else {
            presentSession(.reading(sessionId: id))
            return
        }
        sessionToPresentAfterSheet = .reading(sessionId: id)
        isBookAddPresented = false
    }

    private func presentSessionAfterSheet() {
        guard let route = sessionToPresentAfterSheet else { return }
        sessionToPresentAfterSheet = nil
        presentSession(route)
    }

    func openPending(_ item: Library.Pending) {
        switch item.kind {
        case .review:
            presentSession(.review(sessionId: item.sessionId))
        case .action:
            presentSession(.action(sessionId: item.sessionId))
        case .unknown:
            break
        }
    }

    private func makePickerBookAdd() -> BookAddModel {
        BookAddModel(
            bookAddAPI: bookAddAPI,
            titleMaxLength: bookTitleMaxLength,
            authorMaxLength: bookAuthorMaxLength,
            onAdded: { [weak self] in self?.pickerBookAdded() },
            onOpenBook: { [weak self] id in self?.pickerOpenDuplicateBook(id: id) },
            mode: .addAndStart,
            sessionStartAPI: sessionStartAPI,
            onStarted: { [weak self] id in self?.pickerBookAddStarted(id: id) },
            onStartFailed: { [weak self] text in self?.startFailure = text }
        )
    }

    private func pickerBookAdded() {
        isBookPickerPresented = false
        Task { await load() }
    }

    private func pickerBookAddStarted(id: String) {
        guard isBookPickerOnScreen else {
            presentSession(.reading(sessionId: id))
            return
        }
        sessionStarted(id: id)
    }

    private func pickerOpenDuplicateBook(id: String) {
        isBookPickerPresented = false
        openBook(id: id)
    }

    func bookPickerDidDismiss() {
        isBookPickerOnScreen = false
        presentSessionAfterSheet()
    }

    func bookAddDidDismiss() {
        isBookAddOnScreen = false
        presentSessionAfterSheet()
    }

    private func openDuplicateBook(id: String) {
        isBookAddPresented = false
        openBook(id: id)
    }

    // MARK: 첫 책 카드

    var showsFirstBookCard: Bool { phase == .loaded && (shelf?.readingBookTotal ?? 0) == 0 }

    struct FirstBookCard: Equatable {
        enum Kind: Equatable {
            case first
            case next
        }

        let kind: Kind
        let title: String
        let message: String
    }

    var firstBookCard: FirstBookCard? {
        guard showsFirstBookCard, let shelf else { return nil }
        if shelf.finishedBookCount > 0 {
            return FirstBookCard(
                kind: .next, title: String(localized: .libraryFirstBookNextTitle),
                message: String(localized: .libraryFirstBookNextMessage))
        }
        return FirstBookCard(
            kind: .first, title: String(localized: .libraryFirstBookFirstTitle),
            message: String(localized: .libraryFirstBookFirstMessage))
    }

    var startButtonTitle: String {
        showsFirstBookCard ? String(localized: .libraryBookAddAddAndStart) : String(localized: .libraryStartReading)
    }

    var canTapStartButton: Bool {
        showsFirstBookCard ? !isOffline && !isStartingFirstBook && firstBook.canAdd : canStartReading
    }

    private var isStartingFirstBook = false

    var isStartButtonBusy: Bool { showsFirstBookCard && isStartingFirstBook }

    func tapStartButton() async {
        guard showsFirstBookCard else {
            startReading()
            return
        }
        guard canTapStartButton else { return }
        startFailure = nil
        isStartingFirstBook = true
        defer { isStartingFirstBook = false }
        await firstBook.add()
    }

    private func makeFirstBook() -> BookAddModel {
        BookAddModel(
            bookAddAPI: bookAddAPI,
            titleMaxLength: bookTitleMaxLength,
            authorMaxLength: bookAuthorMaxLength,
            onAdded: { [weak self] in self?.firstBookAdded() },
            onOpenBook: { [weak self] id in self?.openDuplicateBook(id: id) },
            mode: .addAndStart,
            sessionStartAPI: sessionStartAPI,
            onStarted: { [weak self] id in self?.bookAddStarted(id: id) },
            onStartFailed: { [weak self] text in self?.startFailure = text }
        )
    }

    private func firstBookAdded() {
        firstBook = makeFirstBook()
        Task { await load() }
    }

    private func bookAdded() {
        isBookAddPresented = false
        Task { await load() }
    }

    private static let serverDefaultPageLimit = 20

    var todayReview: Library.TodayReview? {
        guard let today = shelf?.todayReview, let highlight = store.libraryTodayHighlight(id: today.highlightId) else {
            return nil
        }
        return Library.TodayReview(reviewId: today.reviewId, highlight: highlight)
    }

    var todayReviewSourceText: String? {
        guard let highlight = todayReview?.highlight else { return nil }
        if let page = highlight.page {
            return String(localized: .librarySourceWithPage(highlight.bookTitle, String(page)))
        }
        return highlight.bookTitle
    }

    struct TodayCard: Equatable {
        let title: String
        let text: String
        let quotedText: String
        let source: String
        let accessibilityLabel: String
        let accessibilityHint: String
    }

    var todayCard: TodayCard? {
        guard let highlight = todayReview?.highlight else { return nil }
        return TodayCard(
            title: String(localized: .libraryTodayTitle),
            text: highlight.text,
            quotedText: "\u{201C}\(highlight.text)\u{201D}",
            source: todayReviewSourceText ?? "",
            accessibilityLabel: String(localized: .libraryTodayAccessibilityLabel(highlight.text)),
            accessibilityHint: String(localized: .libraryTodayAccessibilityHint)
        )
    }

    var sections: [LibrarySection] {
        var sections: [LibrarySection] = []
        if !visiblePending.isEmpty { sections.append(.pending) }
        if todayReview != nil { sections.append(.todayReview) }
        sections.append(isEmptyLibrary ? .emptyLibrary : .reading)
        if !recentHighlights.isEmpty { sections.append(.recentHighlights) }
        if finishedBooksText != nil { sections.append(.finished) }
        return sections
    }

    var recentHighlights: [Library.RecentHighlight] {
        (shelf?.recentHighlightIds ?? []).compactMap { store.libraryHighlight(id: $0) }
    }

    static func sourceText(_ highlight: Library.RecentHighlight) -> String? {
        guard let title = highlight.bookTitle else { return nil }
        return highlight.page.map { String(localized: .librarySourceWithPage(title, String($0))) } ?? title
    }

    var finishedBooksText: String? {
        let count = shelf?.finishedBookCount ?? 0
        return count > 0 ? String(localized: .libraryFinishedCount(count)) : nil
    }

    var finishedTitleText: String { String(localized: .libraryFinishedTitle) }

    var finishedToggleText: String {
        if isFinishedExpanded { return String(localized: .libraryCollapse) }
        return String(localized: .libraryFinishedShow(shelf?.finishedBookCount ?? 0))
    }

    static func sectionHeader(_ section: LibrarySection) -> String? {
        switch section {
        case .pending: String(localized: .libraryPendingContinue)
        case .todayReview: String(localized: .libraryTodayTitle)
        case .reading: String(localized: .libraryReadingHeader)
        case .emptyLibrary: nil
        case .recentHighlights: String(localized: .libraryRecentHeader)
        case .finished: String(localized: .libraryFinishedTitle)
        }
    }

    var finishedCountText: String? {
        let count = shelf?.finishedBookCount ?? 0
        return count > 0 ? String(localized: .libraryFinishedBookCount(count)) : nil
    }

    var finishedAccessibilityValue: String {
        isFinishedExpanded ? Self.disclosureCopy.expanded : Self.disclosureCopy.collapsed
    }

    static var disclosureCopy: DSDisclosureRow.Copy {
        DSDisclosureRow.Copy(
            expanded: String(localized: .libraryExpanded), collapsed: String(localized: .libraryCollapsed))
    }

    var isEmptyLibrary: Bool { (shelf?.readingBookTotal ?? 0) == 0 }

    var library: Library? {
        guard let shelf else { return nil }
        return Library(
            pending: shelf.pending, pendingTotal: shelf.pendingTotal, readingBooks: readingBooks,
            readingBookTotal: shelf.readingBookTotal, todayReview: todayReview, recentHighlights: recentHighlights,
            finishedBookCount: shelf.finishedBookCount, openSession: shelf.openSession)
    }

    /// 책과 문장 값은 `DataStore`에서 ID로 읽는다(ADR 0038).
    private struct Shelf {
        struct TodayReview {
            let reviewId: String
            let highlightId: String
        }

        let pending: [Library.Pending]
        let pendingTotal: Int
        let readingBookIds: [String]
        let readingBookTotal: Int
        let todayReview: TodayReview?
        let recentHighlightIds: [String]
        let finishedBookCount: Int
        let openSession: OpenSession?

        init(_ library: Library) {
            pending = library.pending
            pendingTotal = library.pendingTotal
            readingBookIds = library.readingBooks.map(\.id)
            readingBookTotal = library.readingBookTotal
            todayReview = library.todayReview.map {
                TodayReview(reviewId: $0.reviewId, highlightId: $0.highlight.id)
            }
            recentHighlightIds = library.recentHighlights.map(\.id)
            finishedBookCount = library.finishedBookCount
            openSession = library.openSession
        }
    }

    func relativeText(for date: Date, now: Date = .now) -> String {
        RelativeDay.text(for: date, now: now, timeZone: .current)
    }
}

enum LibrarySection: Equatable {
    case pending
    case todayReview
    case reading
    case emptyLibrary
    case recentHighlights
    case finished
}

struct NoBookAddAPI: BookAddAPI {
    func addBook(title: String, author: String?) async throws -> Book {
        throw APIError.unexpected(status: 0)
    }
}

extension LibraryModel: CustomStringConvertible {
    // 로그에 문장 본문이 남지 않게 한다.
    nonisolated var description: String { "LibraryModel" }
}
