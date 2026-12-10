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
    private let bookSearchAPI: (any BookSearchAPI)?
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
        bookSearchAPI: (any BookSearchAPI)? = nil,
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
        self.bookSearchAPI = bookSearchAPI
        self.openReviewCard = openReviewCard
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

    /// 윗줄 오른쪽 설정 버튼. 서재 경로에 설정(S17)을 넣는다. 내 문장 탭도 같은 목적지를 쓴다(SEO-252).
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
            // 조용히 다시 받아 칸이 생기거나 사라져도 흐려지며 바뀐다.
            DSMotion.perform {
                shelf = Shelf(fresh)
                isOffline = false
                phase = .loaded
            }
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
            let cached = shelf == nil && !userID.isEmpty ? cache.load(userID: userID) : nil
            if let cached { store.fillLibraryFromCache(cached) }
            DSMotion.perform {
                if let cached { shelf = Shelf(cached) }
                isOffline = shelf != nil
                phase = shelf == nil ? .failed : .loaded
            }
        case .failure:
            DSMotion.perform {
                isOffline = false
                phase = shelf == nil ? .failed : .loaded
            }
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
            onStartFailed: { [weak self] text in self?.startFailure = text },
            bookSearchAPI: bookSearchAPI,
            coverURL: { [weak self] id in self?.readingBooks.first { $0.id == id }?.coverUrl }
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

    /// 이어서 하기 줄을 누름(REV-13). 되짚어 보기 줄은 그 세션의 되짚어 보기로 간다.
    func openPending(_ item: Library.Pending) {
        switch item.kind {
        case .review:
            presentSession(.review(sessionId: item.sessionId))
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
            onStartFailed: { [weak self] text in self?.startFailure = text },
            bookSearchAPI: bookSearchAPI,
            coverURL: { [weak self] id in self?.readingBooks.first { $0.id == id }?.coverUrl }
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
        /// 문장. 홈 카드는 쇼츠 장처럼 따옴표 없이 그린다.
        let text: String
        let source: String
        let accessibilityLabel: String
        let accessibilityHint: String
        /// 남긴 날 "오늘", "3일 전", "10월 24일".
        var dateText: String? = nil
        /// 카드 바탕과 표지의 책. 책 id를 모르면 nil(책 색 대신 기본 면).
        var book: TodaySentenceCard.Book? = nil
        /// 울림. 문장 상세를 받기 전이나 고르지 않았으면 nil.
        var feeling: FeelingLine.Content? = nil
        /// 한 줄 감상. 없으면 nil.
        var note: String? = nil
    }

    var todayCard: TodayCard? {
        guard let highlight = todayReview?.highlight else { return nil }
        return TodayCard(
            title: String(localized: .libraryTodayTitle),
            text: highlight.text,
            source: todayReviewSourceText ?? "",
            accessibilityLabel: String(localized: .libraryTodayAccessibilityLabel(highlight.text)),
            accessibilityHint: String(localized: .libraryTodayAccessibilityHint),
            dateText: relativeText(for: highlight.savedAt),
            book: todayBook(highlight),
            feeling: todayFeeling,
            note: todayNote
        )
    }

    /// 오늘의 문장 책. 책 id는 문장 상세에서 읽고, 아직 받지 않았으면 서재의 읽는 책에서 같은 제목을 찾는다.
    private func todayBook(_ highlight: Library.ReviewHighlight) -> TodaySentenceCard.Book? {
        let detailBook = store.highlightDetail(id: highlight.id)?.book
        let bookId = detailBook?.id ?? store.libraryBooks.values.first { $0.title == highlight.bookTitle }?.id
        guard let bookId else { return nil }
        return TodaySentenceCard.Book(
            title: detailBook?.title ?? highlight.bookTitle,
            paletteIndex: BookCoverPalette.index(for: bookId),
            coverURL: store.book(id: bookId)?.coverUrl ?? store.libraryBooks[bookId]?.coverUrl)
    }

    /// 오늘의 문장 울림(별과 단계 이름). 문장 상세를 받기 전이나 고르지 않았으면 nil.
    private var todayFeeling: FeelingLine.Content? {
        guard let id = todayReview?.highlight.id, let rating = store.highlightDetail(id: id)?.feeling?.rating else {
            return nil
        }
        let levels = FeelingCopy.levels
        return FeelingLine.Content(
            rating: rating, levelName: levels.indices.contains(rating - 1) ? levels[rating - 1].name : nil)
    }

    /// 오늘의 문장 한 줄 감상. 비었으면 nil.
    private var todayNote: String? {
        guard let id = todayReview?.highlight.id else { return nil }
        let memo = store.highlightDetail(id: id)?.feeling?.memo.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return memo.isEmpty ? nil : memo
    }

    /// 오늘의 문장 상세를 받아 둔다. 홈 카드의 책 색·울림·감상을 채우고, 누르면 시트가 바로 그린다.
    func loadTodayDetail() async {
        guard let id = todayReview?.highlight.id, store.highlightDetail(id: id) == nil else { return }
        _ = try? await store.loadHighlight(id: id)
    }

    // MARK: 홈 히어로

    /// 홈 맨 위 큰 표지의 책 하나. 읽는 책이 여러 권이면 옆으로 넘겨 고른다.
    struct HeroBook: Equatable, Identifiable {
        let id: String
        let title: String
        let paletteIndex: Int
        let highlightCount: Int
        /// 표지 그림 주소. 없으면 색 표지.
        var coverUrl: URL?

        /// "모은 문장 N개"
        var statsText: String { String(localized: .homeHeroStats(highlightCount)) }
    }

    /// 히어로에서 넘겨 볼 책. 서재 응답의 읽는 책 순서(서버가 최근에 읽은 순으로 준다).
    var heroBooks: [HeroBook] {
        readingBooks.map {
            HeroBook(
                id: $0.id, title: $0.title, paletteIndex: BookCoverPalette.index(for: $0.id),
                highlightCount: $0.highlightCount, coverUrl: $0.coverUrl)
        }
    }

    /// 넘겨서 고른 책 ID. 그 책이 목록에서 빠지면(다 읽음, 지움) 첫 권으로 돌아간다.
    private var selectedHeroBookId: String?

    /// 지금 보이는 히어로 책. "이 책으로 독서 시작"이 이 책으로 연다.
    var heroBook: HeroBook? {
        let books = heroBooks
        return books.first { $0.id == selectedHeroBookId } ?? books.first
    }

    /// 히어로를 옆으로 넘김. 모르는 ID면 바꾸지 않는다.
    func selectHeroBook(id: String?) {
        guard let id, heroBooks.contains(where: { $0.id == id }), id != heroBook?.id else { return }
        selectedHeroBookId = id
        startFailure = nil
    }

    /// 히어로 바탕. 보이는 책의 표지 색을 옅게 편 면, 읽는 책이 없으면 `surfaceSunken`.
    /// 히어로에 보이는 책의 색 번호. 책이 없으면 `nil`.
    var heroPaletteIndex: Int? { heroBook?.paletteIndex }

    var heroTint: Color {
        heroBook.map { BookCoverPalette.heroTint(at: $0.paletteIndex) } ?? DSColor.surfaceSunken
    }

    /// 보이는 책의 "모은 문장 N개"
    var heroStatsText: String? { heroBook?.statsText }

    /// 히어로 "이 책으로 독서 시작"이 세션을 여는 중. 버튼 글자 옆에 작은 돌림표.
    private(set) var isStartingHeroBook = false

    /// 히어로 "이 책으로 독서 시작". 책 고르기 없이 지금 보이는 히어로 책으로 세션을 열고 독서 중 화면을 띄운다.
    /// 이미 열린 세션이 있으면(409) 그 세션으로 간다. 실패하면 버튼 아래 안내(`startReadingHint`).
    func startHeroBook() async {
        guard canStartReading, !isStartingHeroBook, let book = heroBook else { return }
        startFailure = nil
        isStartingHeroBook = true
        defer { isStartingHeroBook = false }
        do {
            let session = try await sessionStartAPI.startSession(bookId: book.id)
            presentSession(.reading(sessionId: session.id))
        } catch SessionStartError.alreadyOpen(let sessionId) {
            presentSession(.reading(sessionId: sessionId))
        } catch {
            startFailure = ErrorText.message(for: error)
        }
    }

    /// 그릴 칸과 순서. 빈 칸은 넣지 않는다.
    var sections: [LibrarySection] {
        var sections: [LibrarySection] = []
        if !visiblePending.isEmpty { sections.append(.pending) }
        if todayReview != nil { sections.append(.todayReview) }
        if !recentHighlights.isEmpty { sections.append(.recentHighlights) }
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

    /// 카드 안 맨 위 소제목(`DSCardTitle`).
    static func sectionHeader(_ section: LibrarySection) -> String {
        switch section {
        case .pending: String(localized: .libraryPendingContinue)
        case .todayReview: String(localized: .libraryTodayTitle)
        case .recentHighlights: String(localized: .libraryRecentHeader)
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
    case recentHighlights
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
