import APIClient
import DesignSystem
import Foundation
import Observation
import SwiftUI

/// 서재(S03) 화면 모델. 칸을 그릴 값과 불러오기 상태를 갖는다.
@MainActor
@Observable
final class LibraryModel {
    typealias Phase = LoadPhase

    private(set) var phase: Phase = .loading
    /// 서재에만 있는 칸(이어서 하기, 책과 문장의 ID, 수). 받은 값 또는 연결이 없을 때 기기 파일의 값.
    /// 책과 문장 값은 `DataStore`에서 ID로 읽는다(ADR 0038).
    private var shelf: Shelf?
    /// 연결이 없어 캐시를 보이는 중.
    private(set) var isOffline = false
    private var isPendingExpanded = false
    private var hasAppeared = false
    /// 마지막으로 불러올 때 문장 수가 오래됐던 책. 그 뒤 다른 화면에서 문장을 지워 늘면 다시 부른다.
    private var countVersionAtLoad = 0
    /// 마지막으로 시작한 불러오기 번호. 늦게 온 옛 응답이 새 응답을 덮지 않게 한다.
    private var loadNumber = 0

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
    /// 복습 카드나 세션 화면이 서재를 덮고 있는지. 덮여 있으면 가이드를 저절로 띄우지 않는다.
    private let isCovered: @MainActor () -> Bool
    private let guideStore: GuideStore

    /// 사용자 가이드 시트(머리 오른쪽 ?).
    var isGuidePresented = false
    /// 지금 열린 가이드가 처음 저절로 뜬 것인지. 마지막 버튼이 "시작하기"가 된다.
    private(set) var guideOpensFirstTime = false
    /// 처음 뜬 가이드를 닫을 때 늘린다. ? 버튼이 튀어 다시 볼 곳을 알린다.
    private(set) var guideHintCount = 0

    /// 서재의 책과 문장을 읽는 곳(ADR 0038). 앱 루트가 만든 하나를 받는다.
    private let store: DataStore

    /// 서재 스택. "최근 문장"이 S13을 쌓는다.
    var path: [HighlightRoute] = []

    /// "독서 시작"으로 연 책 추가 시트.
    var isBookAddPresented = false
    private(set) var bookAdd: BookAddModel?
    /// "독서 시작"으로 연 책 고르기 시트.
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    /// 책 고르기 시트가 화면에 있는지. 닫으라고 한 뒤에도 다 내려갈 때(`bookPickerDidDismiss`)까지 참이다.
    /// 시트 안에 쌓은 책 추가는 201에서 시트를 먼저 닫고 그 뒤 세션을 시작하므로 `isBookPickerPresented`로는 알 수 없다.
    private var isBookPickerOnScreen = false
    /// 시트가 다 닫히면 띄울 세션 화면. 시트가 내려가는 동안 세션 화면을 같이 올리면 두 움직임이 겹친다.
    private var sessionAfterSheet: SessionRoute?
    /// 책 추가 시트가 화면에 있는지. 닫으라고 한 뒤에도 다 내려갈 때(`bookAddDidDismiss`)까지 참이다.
    /// 시작 모드는 201에서 시트를 먼저 닫고(`bookAdded`) 그 뒤 세션을 시작하므로 `isBookAddPresented`로는 알 수 없다.
    private var isBookAddOnScreen = false
    /// 첫 책 카드의 제목 칸(LIB-08). 책 추가 시트와 같은 모델로 넣고 곧바로 독서를 시작한다.
    /// init 끝에서 콜백을 붙인 모델로 바꾸고, 201 뒤 새로 만들어 칸을 비운다.
    private(set) var firstBook = BookAddModel(bookAddAPI: NoBookAddAPI(), titleMaxLength: nil, authorMaxLength: nil)

    /// "N권 더 보기"로 끝까지 받은 읽는 책. 펼치기 전에는 nil. 값은 `DataStore`에서 읽는다.
    var allReadingBooks: [Book]? { allReadingBookIds?.compactMap { store.book(id: $0) } }
    /// 펼친 다 읽은 책.
    var finishedBooks: [Book] { finishedBookIds.compactMap { store.book(id: $0) } }
    /// 받은 책의 ID, 받은 순서. 책 값(제목 등)은 `DataStore`가 갖고, 책 상세에서 고치거나 지우면 바로 바뀐다.
    private var allReadingBookIds: [String]?
    private var finishedBookIds: [String] = []
    /// 다 읽은 책 칸이 펼쳐져 있는지. 머리 오른쪽 화살표가 따른다(QA13-09).
    private(set) var isFinishedExpanded = false
    /// 읽는 책을 끝까지 받아 펼쳤는지. 접어도 받은 목록은 남겨 다시 받지 않는다.
    private(set) var showsAllReadingBooks = false
    private var finishedNextCursor: String?
    private var isLoadingReading = false
    private var isLoadingFinished = false
    /// 다 읽은 책 다음 쪽을 받는 중. 끝 줄 자리에 작은 돌림표(SEO-231). 펼칠 때 첫 쪽 받기는 넣지 않는다.
    private(set) var isLoadingMoreFinished = false
    /// 마지막으로 시작한 다 읽은 책 첫 쪽 불러오기 번호.
    private var finishedLoadNumber = 0

    /// - Parameters:
    ///   - userID: 캐시 이름. 비어 있으면 캐시를 읽지도 쓰지도 않는다(사용자를 가를 수 없다).
    ///   - isSignedIn: 응답이 왔을 때 아직 로그인해 있는지. 로그아웃 뒤 온 응답은 캐시에 쓰지 않는다.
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

    /// 서재가 보일 때. 탭을 오가도 다시 부르지 않는다.
    /// 다만 다른 화면에서 문장을 지워 책별 문장 수가 오래됐으면 다시 부른다. 서버가 세는 값이라 앱이 고치지 않는다(ADR 0038).
    func onAppear() async {
        guard !hasAppeared || store.highlightCountVersion != countVersionAtLoad else { return }
        hasAppeared = true
        countVersionAtLoad = store.highlightCountVersion
        presentGuideIfFirstTime()
        await load()
    }

    // MARK: 사용자 가이드

    /// 머리 오른쪽 ? 버튼.
    func openGuide() {
        guideOpensFirstTime = false
        isGuidePresented = true
    }

    /// 가이드 시트가 닫혔다. 처음 뜬 것이었으면 ? 버튼을 튀게 한다.
    func guideDidDismiss() {
        if guideOpensFirstTime { guideHintCount += 1 }
        guideOpensFirstTime = false
    }

    /// 이 기기에서 처음이고 서재가 덮여 있지 않으면 가이드를 띄운다. 덮여 있으면 표시를 켜지 않고 다음을 기다린다.
    /// 띄우는 순간 본 것으로 적는다. 넘기다 앱이 꺼져도 다시 저절로 뜨지 않는다(? 버튼이 있다).
    func presentGuideIfFirstTime() {
        // 서재의 다른 시트가 떠 있으면 가이드 시트가 뜨지 않고 표시만 켜진다. 그때도 미룬다.
        guard !guideStore.hasSeenGuide, !isCovered(), !isBookPickerPresented, !isBookAddPresented else { return }
        guideStore.markSeen()
        guideOpensFirstTime = true
        isGuidePresented = true
    }

    /// 책 상세(S15)에서 책을 고치거나, 상태를 바꾸거나, 지웠다. 서재가 다음에 보일 때 `GET /library`를 다시 부른다.
    func bookDidChange() {
        hasAppeared = false
    }

    /// 당겨서 새로 고침.
    func refresh() async { await load() }

    /// "오늘의 문장" 카드 누르기. 복습 카드(S16)를 연다.
    func openTodayReview() {
        guard let todayReview else { return }
        openReviewCard(todayReview.highlight.id, todayReview.reviewId)
    }

    /// "최근 문장" 줄 누르기. 서재 스택에 그 문장의 S13.
    func openRecentHighlight(id: String) {
        path.append(HighlightRoute(highlightId: id))
    }

    /// 윗줄 오른쪽 설정 버튼. 서재 경로에 설정(S17)을 넣는다. 내 문장·해보기 탭도 같은 목적지를 쓴다(SEO-252).
    func openSettings() {
        path.append(.settings)
    }

    /// 읽는 책 카드, 더 보기로 펼친 줄, 다 읽은 책 줄 누르기. 서재 스택에 S15.
    func openBook(id: String) {
        path.append(.book(id))
    }

    /// 앱이 앞으로 왔을 때.
    func sceneBecameActive() async { await load() }

    /// 세션 화면이 닫힌 뒤. 세션이 서재를 바꿨으니(이어서 하기, 읽는 책) 다시 부른다.
    func sessionDidClose() async { await load() }

    /// "다시 해 보기".
    func retry() async { await load() }

    private func load() async {
        loadNumber += 1
        let number = loadNumber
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
        guard number == loadNumber else { return }
        if Task.isCancelled, case .failure = result {
            // 탭을 옮겨 `.task`가 취소돼 받지 못함. 실패로 보지 않고 다음에 보일 때 다시 부른다.
            // 응답을 이미 받았으면 버리지 않고 쓴다(버리면 다음 계기까지 옛 서재가 남는다).
            if shelf == nil { hasAppeared = false }
            return
        }
        switch result {
        case .success(let fresh):
            store.putLibrary(fresh, number: storeNumber)
            shelf = Shelf(fresh)
            // 홈 히어로의 해볼 것과 해본 것 수. 세션 뒤에 늘었을 수 있어 서재를 받을 때마다 다시 받는다.
            Task { await loadHeroActions(force: true) }
            // 서재가 바뀌었으니 펼친 목록은 다시 받는다.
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
            // 열린 세션이 있으면 독서 중 화면으로 간다. 캐시(연결 실패)로는 가지 않는다(서버에서 이미 끝났을 수 있다).
            // 세션 화면이 이미 떠 있으면 `presentSession`이 무시한다.
            if let openSession = fresh.openSession {
                presentSession(.reading(sessionId: openSession.id))
            }
        case .failure(APIError.network):
            // 파일 값은 가장 오래된 요청이다. `DataStore`에 서버 응답이 이미 있으면 그것을 덮지 않는다.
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

    /// 책 추가 시트가 닫힌 뒤 세션 시작이 실패한 문구. 독서 시작을 다시 누르면 지운다.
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

    /// 이어서 하기를 편 뒤 목록 끝 "접기". 숨길 줄이 있을 때만(SEO-228).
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
            // 남은 사진이 없으면 마치기만 남았다(LIB-09).
            if let remaining = item.remainingPhotoCount, remaining > 0 {
                String(localized: .libraryPendingRemaining(remaining))
            } else {
                String(localized: .libraryPendingFinishOnly)
            }
        case .action: String(localized: .libraryPendingSuggestions(item.suggestionCount ?? 0))
        case .unknown: ""
        }
    }

    /// 칩 색. 마치기만 남은 되짚어 보기는 주의 색(SEO-228), 나머지는 기본.
    func chipTone(for item: Library.Pending) -> StatusChip.Tone {
        guard item.kind == .review else { return .brand }
        if let remaining = item.remainingPhotoCount, remaining > 0 { return .brand }
        return .warn
    }

    /// `GET /library`의 읽는 책. 값은 `DataStore`에서 읽어, 책 상세에서 고친 제목이 보이고 지운 책은 빠진다.
    var readingBooks: [Library.ReadingBook] {
        (shelf?.readingBookIds ?? []).compactMap { store.libraryBook(id: $0) }
    }

    /// 읽는 책 색 표지 하나.
    struct CoverBook: Equatable, Identifiable {
        let id: String
        let title: String
        /// "문장 N"
        let captionText: String
        let paletteIndex: Int
        let highlightCount: Int
    }

    /// 표지를 가로로 넘길지, 큰 글자에서 세로 줄로 그릴지.
    enum CoverLayout: Equatable {
        case carousel
        case list
    }

    /// 고정 크기 표지 안에서 큰 제목이 잘리므로 손쉬운 사용 글자 크기에서는 세로 줄로 그린다.
    static func coverLayout(isAccessibilitySize: Bool) -> CoverLayout {
        isAccessibilitySize ? .list : .carousel
    }

    /// 받은 읽는 책, 펼친 뒤에는 그 뒤에 새로 받은 책을 겹치지 않게 붙인다.
    var coverBooks: [CoverBook] {
        var books = readingBooks.map { (id: $0.id, title: $0.title, count: $0.highlightCount) }
        if showsAllReadingBooks, let all = allReadingBooks {
            // 쪽 사이에 목록이 밀려 같은 책이 두 번 와도 표지는 하나만 둔다.
            var known = Set(books.map(\.id))
            for book in all where known.insert(book.id).inserted {
                books.append((id: book.id, title: book.title, count: book.highlightCount))
            }
        }
        return books.map {
            CoverBook(
                id: $0.id, title: $0.title, captionText: String(localized: .libraryHighlightCount($0.count)),
                paletteIndex: BookCoverPalette.index(for: $0.id), highlightCount: $0.count)
        }
    }

    /// "N권 더 보기". N은 아직 보이지 않는 책 수(QA13-09).
    var allReadingBooksText: String? {
        guard let shelf, !showsAllReadingBooks, shelf.readingBookTotal > shelf.readingBookIds.count else {
            return nil
        }
        return String(localized: .libraryReadingMore(shelf.readingBookTotal - shelf.readingBookIds.count))
    }

    /// 읽는 책 "접기". 받은 목록은 남겨 두어 다시 펼 때 받지 않는다.
    func hideAllReadingBooks() {
        DSMotion.perform { showsAllReadingBooks = false }
    }

    /// 읽는 책을 `nextCursor`가 nil일 때까지 받아 펼친다. 실패하면 펼치지 않는다.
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
        var seen: Set<String> = []
        repeat {
            guard let page = try? await store.loadBooks(status: .reading, cursor: cursor, limit: nil) else { return }
            ids += page.items.map(\.id)
            cursor = page.nextCursor
            // 같은 커서가 다시 오면 끝없이 돌지 않게 멈춘다.
            if let next = cursor, !seen.insert(next).inserted { break }
        } while cursor != nil
        DSMotion.perform {
            allReadingBookIds = ids
            showsAllReadingBooks = true
        }
    }

    /// "다 읽은 책" 펼침. 받은 목록이 없을 때만 첫 쪽을 받는다.
    func expandFinishedBooks() async {
        DSMotion.perform { isFinishedExpanded = true }
        guard finishedBookIds.isEmpty else { return }
        await loadFirstFinishedPage()
    }

    /// 서재를 다시 받을 때마다 부른다. 앞 요청이 돌고 있어도 새로 부르고, 늦게 온 앞 응답은 버린다
    /// (앞 요청을 기다리면 그 사이 바뀐 문장 수가 빠진다).
    private func loadFirstFinishedPage() async {
        finishedLoadNumber += 1
        let number = finishedLoadNumber
        isLoadingFinished = true
        // 앞 다음 쪽 받기의 결과는 버리니 그 돌림표도 지금 끈다.
        isLoadingMoreFinished = false
        defer { if number == finishedLoadNumber { isLoadingFinished = false } }
        guard let page = try? await store.loadBooks(status: .finished, cursor: nil, limit: Self.pageSize),
            number == finishedLoadNumber
        else { return }
        // 펼친 뒤 받은 줄이 툭 생기지 않고 들어온다. 같은 쪽이면 다시 움직이지 않는다.
        let ids = page.items.map(\.id)
        if ids != finishedBookIds {
            DSMotion.perform { finishedBookIds = ids }
        }
        finishedNextCursor = page.nextCursor
    }

    /// "다 읽은 책" 접기. 받은 목록은 남겨 다시 펼 때 받지 않는다. 서재를 다시 받으면 비운다.
    func collapseFinishedBooks() {
        DSMotion.perform { isFinishedExpanded = false }
    }

    /// 다 읽은 책 목록 끝에 닿음. 다음 쪽이 없으면 부르지 않는다.
    func loadMoreFinishedBooks() async {
        guard !isLoadingFinished, let cursor = finishedNextCursor else { return }
        let number = finishedLoadNumber
        isLoadingFinished = true
        isLoadingMoreFinished = true
        defer {
            if number == finishedLoadNumber {
                isLoadingFinished = false
                isLoadingMoreFinished = false
            }
        }
        guard let page = try? await store.loadBooks(status: .finished, cursor: cursor, limit: Self.pageSize),
            number == finishedLoadNumber
        else {
            return
        }
        // 쪽 사이에 목록이 바뀌어 같은 책이 다시 오면 거른다.
        let known = Set(finishedBookIds)
        finishedBookIds += page.items.map(\.id).filter { !known.contains($0) }
        finishedNextCursor = page.nextCursor == cursor ? nil : page.nextCursor
    }

    /// "독서 시작". 책이 하나도 없으면 책 추가 시트(시작 모드), 있으면 책 고르기 시트를 연다.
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

    /// "읽고 있는 책" 소제목 오른쪽 +(SEO-256). 책만 더하고 서재로 돌아온다. 독서는 시작하지 않는다.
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

    /// 책 고르기의 시작(201) 또는 이미 열린 세션(409). 시트를 닫고, 다 닫힌 뒤(`bookPickerDidDismiss`) 세션 화면을 띄운다.
    private func sessionStarted(id: String) {
        sessionAfterSheet = .reading(sessionId: id)
        isBookPickerPresented = false
    }

    /// 책 추가의 시작(시작 모드 201 뒤, 또는 같은 책 안내의 "그 책으로 독서 시작").
    /// 시트가 아직 화면에 있으면 닫고, 다 닫힌 뒤(`bookAddDidDismiss`) 세션 화면을 띄운다.
    /// 시트가 이미 다 내려갔거나 첫 책 카드(시트 없음)면 바로 띄운다.
    private func bookAddStarted(id: String) {
        guard isBookAddOnScreen else {
            presentSession(.reading(sessionId: id))
            return
        }
        sessionAfterSheet = .reading(sessionId: id)
        isBookAddPresented = false
    }

    /// 닫힌 시트가 맡겨 둔 세션 화면을 띄운다.
    private func presentSessionAfterSheet() {
        guard let route = sessionAfterSheet else { return }
        sessionAfterSheet = nil
        presentSession(route)
    }

    /// 이어서 하기 줄을 누름(REV-13). 되짚어 보기 줄은 그 세션의 되짚어 보기로, 해보기 줄은 그 세션의 해보기 제안(S10)으로 간다.
    func openPending(_ item: Library.Pending) {
        switch item.kind {
        case .review:
            presentSession(.review(sessionId: item.sessionId))
        case .action:
            // 그 세션의 S10. 서버가 같은 제안과 남은 횟수를 준다(ACT-07).
            presentSession(.action(sessionId: item.sessionId))
        case .unknown:
            break
        }
    }

    /// 책 고르기의 "새 책 추가"가 시트 안에 쌓는 책 추가(시작 모드). 시트를 바꾸지 않는다(SEO-209).
    /// 201이면 고르기 시트를 닫고 서재를 다시 부른다. 세션 화면은 시트가 다 닫힌 뒤(`bookPickerDidDismiss`) 띄운다.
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

    /// 시트 안 책 추가의 201 뒤: 고르기 시트를 닫고 서재를 다시 불러온다. 세션 시작은 책 추가 모델이 이어서 한다.
    private func pickerBookAdded() {
        isBookPickerPresented = false
        Task { await load() }
    }

    /// 시트 안 책 추가의 세션 시작. 고르기 시트가 아직 화면에 있으면 닫고, 다 닫힌 뒤 세션 화면을 띄운다.
    private func pickerBookAddStarted(id: String) {
        guard isBookPickerOnScreen else {
            presentSession(.reading(sessionId: id))
            return
        }
        sessionStarted(id: id)
    }

    /// 시트 안 책 추가의 같은 책 안내 "책 보기". 고르기 시트를 닫고 서재 스택에 그 책 상세를 쌓는다.
    private func pickerOpenDuplicateBook(id: String) {
        isBookPickerPresented = false
        openBook(id: id)
    }

    /// 책 고르기 시트가 다 닫혔을 때(뷰의 `onDismiss`).
    func bookPickerDidDismiss() {
        isBookPickerOnScreen = false
        presentSessionAfterSheet()
    }

    /// 책 추가 시트가 다 닫혔을 때(뷰의 `onDismiss`).
    func bookAddDidDismiss() {
        isBookAddOnScreen = false
        presentSessionAfterSheet()
    }

    /// 같은 책 안내의 "책 보기". 시트를 닫고 서재 스택에 그 책 상세를 쌓는다.
    private func openDuplicateBook(id: String) {
        isBookAddPresented = false
        openBook(id: id)
    }

    // MARK: 첫 책 카드

    /// 읽는 책이 없는 서재(LIB-08). 다 읽은 책 수와 상관없다. 불러오는 중과 불러오기 실패에는 없다.
    var showsFirstBookCard: Bool { phase == .loaded && (shelf?.readingBookTotal ?? 0) == 0 }

    /// 첫 책 카드의 문구. 다 읽은 책이 있으면 "다음 책" 문구.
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

    /// 떠 있는 버튼 이름. 첫 책 카드가 보이면 카드의 제목으로 넣고 시작한다.
    var startButtonTitle: String {
        showsFirstBookCard ? String(localized: .libraryBookAddAddAndStart) : String(localized: .libraryStartReading)
    }

    var canTapStartButton: Bool {
        showsFirstBookCard ? !isOffline && !isStartingFirstBook && firstBook.canAdd : canStartReading
    }

    /// 첫 책 카드로 넣고 시작하는 중. 201 뒤 제목 칸을 새로 비워도, 세션 시작이 끝날 때까지 다른 제목을 넣지 않는다.
    private var isStartingFirstBook = false

    /// 떠 있는 "추가하고 독서 시작"이 책을 넣고 독서를 시작하는 중. 버튼 글자 옆에 작은 돌림표(SEO-231).
    var isStartButtonBusy: Bool { showsFirstBookCard && isStartingFirstBook }

    /// 떠 있는 버튼과 제목 칸의 이동 키. 첫 책 카드가 보이면 카드의 제목으로 넣고 시작, 아니면 `startReading()`.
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

    /// 첫 책 카드의 201 뒤: 제목 칸을 비우고 서재를 다시 불러온다. 읽는 책이 1권이 되어 카드가 사라진다.
    /// 세션 시작은 앞 모델이 이어서 한다.
    private func firstBookAdded() {
        firstBook = makeFirstBook()
        Task { await load() }
    }

    /// 201 뒤: 시트를 닫고 서재를 다시 불러온다.
    private func bookAdded() {
        isBookAddPresented = false
        Task { await load() }
    }

    /// 목록 한 쪽 크기(서버 `?limit` 기본값).
    private static let pageSize = 20

    /// 오늘의 문장. 본문은 `DataStore`에서 읽어 문장 상세에서 고친 글이 보인다.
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

    /// 오늘의 문장 카드(S03, `TodaySentenceCard`). 복습할 문장이 없으면 nil.
    struct TodayCard: Equatable {
        let title: String
        /// 따옴표 없는 문장. 카드(`TodaySentenceCard`)가 따옴표를 붙인다.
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

    // MARK: 홈 히어로

    /// 홈 맨 위 큰 표지의 책. 서재 응답의 읽는 책 첫 권(서버가 최근에 읽은 순으로 준다).
    struct HeroBook: Equatable {
        let id: String
        let title: String
        let paletteIndex: Int
        let highlightCount: Int
    }

    var heroBook: HeroBook? {
        guard let book = readingBooks.first else { return nil }
        return HeroBook(
            id: book.id, title: book.title, paletteIndex: BookCoverPalette.index(for: book.id),
            highlightCount: book.highlightCount)
    }

    /// 히어로 바탕. 읽는 책이 있으면 그 표지 색을 옅게 편 면, 없으면 `surfaceSunken`.
    var heroTint: Color {
        heroBook.map { BookCoverPalette.heroTint(at: $0.paletteIndex) } ?? DSColor.surfaceSunken
    }

    /// 히어로 책의 해본 것 수. `GET /actions?bookId=`의 `counts.done`. 받기 전이나 실패하면 0.
    private(set) var heroDoneCount = 0
    /// 히어로 책의 해볼 것 하나(가장 위). 값은 `DataStore`에서 읽어 해보기 상세에서 고친 글이 보인다.
    private var heroTodoId: String?
    /// 마지막으로 히어로 해보기를 받은 책. 같은 책이면 서재를 다시 받을 때마다 부르지 않는다.
    private var heroActionsBookId: String?

    var heroTodo: Action? {
        guard let heroTodoId, let action = store.action(id: heroTodoId), action.doneAt == nil else { return nil }
        return action
    }

    /// "모은 문장 N개, 해본 것 N개"
    var heroStatsText: String? {
        guard let heroBook else { return nil }
        return String(localized: .homeHeroStats(heroBook.highlightCount, heroDoneCount))
    }

    /// 히어로 책의 해볼 것과 해본 것 수를 받는다. 실패하면 줄을 숨기고 수는 0.
    func loadHeroActions(force: Bool = false) async {
        guard let book = heroBook else {
            heroTodoId = nil
            heroDoneCount = 0
            heroActionsBookId = nil
            return
        }
        guard force || heroActionsBookId != book.id else { return }
        heroActionsBookId = book.id
        guard let page = try? await store.loadActions(status: .todo, bookId: book.id, cursor: nil, limit: 1),
            heroBook?.id == book.id
        else { return }
        DSMotion.perform {
            heroTodoId = page.items.first?.id
            heroDoneCount = page.counts.done
        }
    }

    /// 해볼 것 줄 누르기. 홈 스택에 해보기 상세(S18).
    func openAction(id: String) {
        path.append(.action(id))
    }

    /// 그릴 칸과 순서. 빈 칸은 넣지 않는다.
    var sections: [LibrarySection] {
        var sections: [LibrarySection] = []
        if !visiblePending.isEmpty { sections.append(.pending) }
        if todayReview != nil { sections.append(.todayReview) }
        sections.append(isEmptyLibrary ? .emptyLibrary : .reading)
        if !recentHighlights.isEmpty { sections.append(.recentHighlights) }
        if finishedBooksText != nil { sections.append(.finished) }
        return sections
    }

    /// 최근 문장. 값은 `DataStore`에서 읽어, 문장 상세에서 고친 본문과 쪽수가 보이고 지운 문장은 빠진다.
    var recentHighlights: [Library.RecentHighlight] {
        (shelf?.recentHighlightIds ?? []).compactMap { store.libraryHighlight(id: $0) }
    }

    /// 최근 문장 출처 "책 제목, N쪽"(QA10-09). 쪽이 없으면 책 제목만, 책 제목이 없으면 nil.
    static func sourceText(_ highlight: Library.RecentHighlight) -> String? {
        guard let title = highlight.bookTitle else { return nil }
        return highlight.page.map { String(localized: .librarySourceWithPage(title, String($0))) } ?? title
    }

    var finishedBooksText: String? {
        let count = shelf?.finishedBookCount ?? 0
        return count > 0 ? String(localized: .libraryFinishedCount(count)) : nil
    }

    /// 다 읽은 책 펼침 줄의 이름(SEO-228).
    var finishedTitleText: String { String(localized: .libraryFinishedTitle) }

    /// 다 읽은 책 칸의 펼침 줄 이름(SEO-252). 소제목 "다 읽은 책" 아래, 접힘이면 "N권 보기", 펼침이면 "접기".
    var finishedToggleText: String {
        if isFinishedExpanded { return String(localized: .libraryCollapse) }
        return String(localized: .libraryFinishedShow(shelf?.finishedBookCount ?? 0))
    }

    /// 칸 위 소제목(SEO-252). 카드 밖에 `DSSectionHeader`로 그린다. 빈 서재의 첫 책 카드는 소제목이 없다.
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

    /// 펼침 줄을 VoiceOver가 읽는 문구.
    static var disclosureCopy: DSDisclosureRow.Copy {
        DSDisclosureRow.Copy(
            expanded: String(localized: .libraryExpanded), collapsed: String(localized: .libraryCollapsed))
    }

    var isEmptyLibrary: Bool { (shelf?.readingBookTotal ?? 0) == 0 }

    /// 보이는 서재를 응답 모양으로 다시 짠 값. 화면 칸과 `DataStore`에서 읽으므로 따로 들고 있지 않는다.
    var library: Library? {
        guard let shelf else { return nil }
        return Library(
            pending: shelf.pending, pendingTotal: shelf.pendingTotal, readingBooks: readingBooks,
            readingBookTotal: shelf.readingBookTotal, todayReview: todayReview, recentHighlights: recentHighlights,
            finishedBookCount: shelf.finishedBookCount, openSession: shelf.openSession)
    }

    /// 서재에만 있는 칸. 책과 문장은 ID만 둔다.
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

/// 서재(S03)의 칸. `LibraryModel.sections`가 순서를 정한다.
enum LibrarySection: Equatable {
    case pending
    case todayReview
    case reading
    case emptyLibrary
    case recentHighlights
    case finished
}

/// 책 추가 API가 없는 자리(미리 보기, 서재 칸만 보는 테스트).
struct NoBookAddAPI: BookAddAPI {
    func addBook(title: String, author: String?) async throws -> Book {
        throw APIError.unexpected(status: 0)
    }
}

extension LibraryModel: CustomStringConvertible {
    /// 문장 본문을 담지 않는다.
    nonisolated var description: String { "LibraryModel" }
}
