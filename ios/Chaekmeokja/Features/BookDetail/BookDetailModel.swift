import APIClient
import DesignSystem
import Foundation
import Observation

/// 책 상세(S15) 화면 모델. 모양은 `v2-BookDetail`, `v2-LoadError` 보드.
///
/// 책, 문장 3줄, 해볼 것 3줄, 해본 것 3줄을 함께 부른다.
@MainActor
@Observable
final class BookDetailModel {
    typealias Phase = LoadPhase

    /// "독서 기록" 줄 하나.
    struct SessionRow: Equatable, Identifiable {
        let id: String
        /// "11월 7일", 해가 다르면 "2025년 12월 30일".
        let dateText: String
        /// "문장 N개"
        let highlightCountText: String
        /// 읽은 분(내림), 1분 미만은 "1분 미만".
        let readTimeText: String
    }

    /// "이 책의 문장" 줄 하나.
    struct HighlightRow: Equatable, Identifiable {
        let id: String
        let text: String
        /// "N쪽", 쪽이 없으면 nil.
        let pageText: String?
    }

    /// "이 책의 해보기" 줄 하나.
    struct ActionRow: Equatable, Identifiable {
        let id: String
        let content: String
        /// 체크 원을 채우는지. 원은 보기 전용이다(QA13-11).
        let isDone: Bool
        /// "해볼 것" 또는 "해본 것". 화면에는 그리지 않고 VoiceOver 값으로만 쓴다.
        var statusText: String {
            isDone ? String(localized: .bookDetailActionDone) : String(localized: .bookDetailActionTodo)
        }
    }

    /// 지우기가 409 `BOOK_HAS_OPEN_SESSION`일 때의 알림.
    struct Alert: Equatable {
        let title: String
        let message: String
    }

    nonisolated static let previewCount = 3

    let id: String
    private(set) var phase: Phase = .loading
    /// 책. `DataStore`에서 읽어, 고치기 응답이나 다른 화면의 바꿈이 바로 보인다.
    var book: BookDetail? { store.bookDetail(id: id) }
    /// 책을 한 번 받았는지. 다른 화면이 이미 넣은 책이 있어도 처음 보일 때는 문장·해보기와 함께 받는다.
    private var hasLoadedBook = false
    /// 마지막으로 불러올 때의 `DataStore` 쪽수 번호. 다른 화면에서 쪽수를 고쳤으면 다시 보일 때 다시 받는다.
    private var pageVersionAtLoad = 0
    /// "이 책의 문장" 칸의 문장 ID. 본문은 `DataStore`에서 읽어, 문장 상세에서 고치거나 지우면 바로 바뀐다.
    private var highlightIds: [String] = []
    private var highlights: [Highlight] { highlightIds.compactMap { store.highlight(id: $0) } }
    /// 마지막 "이 책의 문장" 요청이 실패했는지. 실패와 문장 0개를 가른다.
    private var highlightsFailed = false
    /// "이 책의 해보기" 칸의 해보기 ID. 값은 `DataStore`에서 읽어, 해보기 상세에서 상태를 바꾸면 바로 바뀐다.
    private var todoActionIds: [String] = []
    private var doneActionIds: [String] = []

    /// 고치기 시트.
    var isEditSheetPresented = false

    /// 독서 기록 줄을 눌러 여는 그 독서의 결산(다시 보기). 닫으면 nil.
    struct SummaryTarget: Identifiable, Equatable {
        let id: String
    }

    var summaryTarget: SummaryTarget?

    /// 독서 기록 줄을 누름. 그 독서의 결산을 연다(기록은 끝난 독서만 온다).
    func openSummary(sessionId: String) {
        guard summaryTarget == nil else { return }
        summaryTarget = SummaryTarget(id: sessionId)
    }

    func closeSummary() {
        summaryTarget = nil
    }
    var editTitle = "" {
        // 고른 책의 제목을 고치면 다른 책이다. 고른 표지를 버린다.
        didSet { if let editPicked, editTitle != editPicked.title { self.editPicked = nil } }
    }
    var editAuthor = ""
    /// 출판사(선택). 비우고 저장하면 지운다.
    var editPublisher = ""
    /// 책 찾기. nil이면(app-config `bookSearchEnabled`가 꺼짐) 제목과 저자만 고친다.
    let editSearch: BookSearchModel?
    /// 고치기 시트에서 책 찾기로 고른 책. 저장하면 표지 주소·ISBN·출판사를 함께 바꾼다.
    private(set) var editPicked: FoundBook?
    private(set) var isSaving = false
    /// 409 `BOOK_DUPLICATE`면 제목 아래 "이미 서재에 있는 책이에요".
    private(set) var editTitleError: String?
    /// 422면 서버 `message`, 그 밖의 실패는 다시 하라는 문구.
    private(set) var editError: String?
    /// 고치기를 시작할 때의 제목과 저자. 같은 값이면 저장이 꺼진다.
    private var initialEditTitle = ""
    private var initialEditAuthor = ""
    private var initialEditPublisher = ""

    private var isChangingStatus = false
    /// 상태 바꾸기 실패.
    private(set) var statusError: String?

    var isDeleteConfirmPresented = false
    private var isDeleting = false
    /// 409 `BOOK_HAS_OPEN_SESSION`. 화면은 "확인"을 누르면 `dismissAlert()`를 부른다.
    private(set) var openSessionAlert: Alert?
    /// 지우기 실패(연결 등). 책은 그대로다.
    private(set) var deleteError: String?

    private let store: DataStore
    private let titleMaxLength: Int?
    private let authorMaxLength: Int?
    /// "기록 N개 더 보기"를 눌렀다(QA10-10).
    private(set) var showsAllSessions = false
    private let openRoute: @MainActor (AppRoute) -> Void
    private let onBookChanged: @MainActor () -> Void
    private let onDeleted: @MainActor () -> Void
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone
    private let sessionStartAPI: any SessionStartAPI
    private let presentSession: @MainActor (SessionRoute) -> Void

    /// 독서 시작 요청 중(LIB-07).
    private var isStarting = false
    /// 마지막으로 시작한 전체 불러오기 번호. 늦게 온 앞 응답이 새 값을 덮지 않게 한다.
    private var loadNumber = 0
    /// 마지막으로 시작한 해보기 칸 불러오기 번호(전체 불러오기도 올린다).
    private var actionsLoadNumber = 0
    /// 책 고치기, 상태 바꾸기가 성공한 수. 그 전에 시작한 불러오기의 책 정보는 버린다(문장, 해보기 칸은 쓴다).
    /// 독서 시작 실패(연결, 5xx). 버튼 위에 보인다.
    private(set) var startReadingError: String?

    /// - Parameters:
    ///   - titleMaxLength: app-config `bookTitleMaxLength`. nil이면 앱이 막지 않고 서버 422를 보인다.
    ///   - authorMaxLength: app-config `bookAuthorMaxLength`. 같음.
    ///   - openRoute: 문장·해보기 줄을 누를 때. 부르는 쪽 스택에 쌓는다.
    ///   - onBookChanged: 고치기·상태 바꾸기·지우기가 성공한 뒤. 서재가 다음에 보일 때 다시 부르게 한다.
    ///   - onDeleted: 지우기가 204 또는 404일 때. 부르는 쪽이 서재로 돌아간다.
    ///   - sessionStartAPI: 독서 시작(LIB-07) `POST /sessions`.
    ///   - presentSession: 시작한 세션(201) 또는 이미 열린 세션(409)의 S05를 띄운다.
    init(
        id: String,
        store: DataStore,
        titleMaxLength: Int? = nil,
        authorMaxLength: Int? = nil,
        openRoute: @escaping @MainActor (AppRoute) -> Void,
        onBookChanged: @escaping @MainActor () -> Void = {},
        onDeleted: @escaping @MainActor () -> Void = {},
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        sessionStartAPI: any SessionStartAPI = NoSessionStartAPI(),
        presentSession: @escaping @MainActor (SessionRoute) -> Void = { _ in },
        bookSearchAPI: (any BookSearchAPI)? = nil
    ) {
        self.editSearch = bookSearchAPI.map(BookSearchModel.init(api:))
        self.id = id
        self.store = store
        self.titleMaxLength = titleMaxLength
        self.authorMaxLength = authorMaxLength
        self.openRoute = openRoute
        self.onBookChanged = onBookChanged
        self.onDeleted = onDeleted
        self.now = now
        self.timeZone = timeZone
        self.sessionStartAPI = sessionStartAPI
        self.presentSession = presentSession
        // 앞서 받은 책이 있으면 불러오는 중 없이 바로 그리고, 보인 뒤 문장·해보기와 함께 조용히 새로 받는다.
        if store.bookDetail(id: id) != nil { phase = .loaded }
    }

    // MARK: 보이는 값

    var title: String { book?.title ?? "" }

    /// 이 책의 문장을 지워 문장 수를 다시 받아야 하는지(`DataStore`).
    var isHighlightCountStale: Bool { store.isHighlightCountStale(bookId: id) }

    /// 저자가 없으면 nil(줄을 그리지 않는다).
    var authorText: String? {
        guard let author = book?.author, !author.isEmpty else { return nil }
        return author
    }

    var statusChipText: String {
        book?.status == .finished
            ? String(localized: .bookDetailStatusFinished) : String(localized: .bookDetailStatusReading)
    }

    var notFoundMessage: String? { phase == .notFound ? String(localized: .bookDetailNotFound) : nil }

    var failureMessage: String? { phase == .failed ? String(localized: .bookDetailLoadFailed) : nil }

    var showsSessions: Bool { !(book?.sessions.isEmpty ?? true) }

    var sessionRows: [SessionRow] {
        let now = now()
        let sessions = book?.sessions ?? []
        let shown = showsAllSessions ? sessions : Array(sessions.prefix(Self.previewCount))
        return shown.map { session in
            SessionRow(
                id: session.id,
                dateText: RelativeDay.dayText(for: session.startedAt, now: now, timeZone: timeZone),
                highlightCountText: String(localized: .bookDetailSessionHighlightCount(session.highlightCount)),
                readTimeText: Self.readTimeText(seconds: session.readSeconds)
            )
        }
    }

    /// 최신 3개 밖의 기록이 있으면 "기록 N개 더 보기"(QA10-10). 펴면 nil.
    var moreSessionsText: String? {
        guard !showsAllSessions else { return nil }
        let hidden = (book?.sessions.count ?? 0) - Self.previewCount
        return hidden > 0 ? String(localized: .bookDetailSessionMore(hidden)) : nil
    }

    func showAllSessions() {
        DSMotion.perform { showsAllSessions = true }
    }

    /// 기록을 편 뒤 "접기". 숨길 기록이 있을 때만(QA13-09).
    var showsCollapseSessions: Bool {
        showsAllSessions && (book?.sessions.count ?? 0) > Self.previewCount
    }

    func hideAllSessions() {
        DSMotion.perform { showsAllSessions = false }
    }

    /// 펼침 줄을 VoiceOver가 읽는 문구.
    static var disclosureCopy: DSDisclosureRow.Copy {
        DSDisclosureRow.Copy(
            expanded: String(localized: .bookDetailExpanded), collapsed: String(localized: .bookDetailCollapsed))
    }

    /// 머리 면 색 번호. 서재 표지와 같은 색(책 ID로 늘 같다).
    var headerPaletteIndex: Int { BookCoverPalette.index(for: id) }

    /// 받은 세션보다 전체가 많으면 "최근 N번만 보여요". 기록을 다 편 뒤에만 보인다(QA10-10).
    var sessionsLimitText: String? {
        guard let book, moreSessionsText == nil, book.sessionTotal > book.sessions.count, !book.sessions.isEmpty else {
            return nil
        }
        return String(localized: .bookDetailSessionLimit(book.sessions.count))
    }

    var showsHighlights: Bool { !highlightRows.isEmpty }

    /// 문장을 하나도 못 받았을 때 "문장을 불러오지 못했어요"와 다시 해 보기를 보인다.
    var showsHighlightsFailure: Bool { book != nil && highlightsFailed && highlights.isEmpty }

    var highlightRows: [HighlightRow] {
        highlights.prefix(Self.previewCount).map { highlight in
            HighlightRow(
                id: highlight.id, text: highlight.text,
                pageText: highlight.page.map { String(localized: .bookDetailHighlightPage(String($0))) })
        }
    }

    var allHighlightsText: String? {
        guard let book, book.highlightCount > highlightRows.count, showsHighlights else { return nil }
        return String(localized: .bookDetailHighlightAll(book.highlightCount))
    }

    var showsActions: Bool { !actionRows.isEmpty }

    /// 해볼 것 먼저, 그다음 해본 것, 합쳐 3줄. 줄은 받은 칸에 두고 체크는 `DataStore`의 지금 상태로 그린다.
    var actionRows: [ActionRow] {
        let actions = (todoActionIds + doneActionIds).compactMap { store.action(id: $0) }
        return actions.prefix(Self.previewCount).map {
            ActionRow(id: $0.id, content: $0.content, isDone: $0.status == .done)
        }
    }

    var allActionsText: String? {
        guard let book, book.actionCount > actionRows.count, showsActions else { return nil }
        return String(localized: .bookDetailActionAll(book.actionCount))
    }

    /// 문장도 해보기도 없으면 두 칸이 모두 숨으므로, 여기에 무엇이 모이는지 한 줄로 알린다(QA1-10).
    var emptyHintText: String? {
        guard book != nil, !showsHighlights, !showsHighlightsFailure, !showsActions else { return nil }
        return String(localized: .bookDetailEmptyHint)
    }

    /// 읽은 분은 내림한다. 59초를 "1분"으로 보이지 않는다.
    static func readTimeText(seconds: Int) -> String {
        let minutes = seconds / 60
        return minutes < 1
            ? String(localized: .bookDetailReadTimeUnderMinute) : String(localized: .bookDetailReadTimeMinutes(minutes))
    }

    // MARK: 불러오기

    func onAppear() async {
        guard !hasLoadedBook else { return }
        await load()
    }

    func retry() async {
        await load()
    }

    /// 책을 고치거나 상태를 바꾼 뒤(단위 5) 등 다시 부를 때.
    func reload() async {
        await load()
    }

    /// S18에서 돌아옴. 해보기 칸만 다시 부른다.
    func returnedFromAction() async {
        await loadActions()
    }

    /// 처음 보인 뒤 다시 보였다(스택 위 화면이나 다른 탭에서 돌아옴). 문장을 지워 문장 수가 오래됐거나 다른 화면에서
    /// 쪽수를 고쳤으면(같은 사진의 다른 문장도 바뀜) 다 다시 받고, 아니면 해보기 칸만. 문장 글은 `DataStore`에서 읽어 이미 새 값이다.
    func didBecomeVisible() async {
        if isHighlightCountStale || store.highlightPageVersion != pageVersionAtLoad {
            await reload()
        } else {
            await returnedFromAction()
        }
    }

    private func load() async {
        loadNumber += 1
        actionsLoadNumber += 1
        pageVersionAtLoad = store.highlightPageVersion
        let number = loadNumber
        let actionsNumber = actionsLoadNumber
        if book == nil { phase = .loading }
        let store = store
        let id = id
        // 늦게 온 책 응답이 고친 책을 덮지 않게 하는 것은 `DataStore`가 맡는다.
        async let detail = Self.fetch { try await store.loadBook(id: id) }
        async let highlights = try? store.loadHighlights(
            bookId: id, query: nil, cursor: nil, limit: Self.previewCount)
        async let actions = Self.fetchActions(store: store, bookId: id)
        let (detailResult, highlightsResult, actionsResult) = await (detail, highlights, actions)
        // 늦게 온 앞 응답이 새 값(고친 책, 새 문장)을 덮지 않게 한다.
        guard number == loadNumber else { return }
        switch detailResult {
        case .success:
            hasLoadedBook = true
            // 문장 수를 새로 받았다.
            store.markHighlightCountFresh(bookId: id)
            phase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            phase = .notFound
        case .failure:
            if book == nil { phase = .failed }
        }
        applyHighlights(highlightsResult)
        if actionsNumber == actionsLoadNumber { apply(actionsResult) }
    }

    /// "이 책의 문장"의 "다시 해 보기". 문장 칸만 다시 부른다.
    func retryHighlights() async {
        let page = try? await store.loadHighlights(bookId: id, query: nil, cursor: nil, limit: Self.previewCount)
        applyHighlights(page)
    }

    /// 실패하면 받은 문장은 두고 실패만 적는다.
    private func applyHighlights(_ page: HighlightPage?) {
        guard let page else {
            highlightsFailed = true
            return
        }
        highlightIds = page.items.map(\.id)
        highlightsFailed = false
    }

    private func loadActions() async {
        actionsLoadNumber += 1
        let number = actionsLoadNumber
        let actions = await Self.fetchActions(store: store, bookId: id)
        guard number == actionsLoadNumber else { return }
        apply(actions)
    }

    private func apply(_ actions: (todo: ActionPage?, done: ActionPage?)) {
        if let page = actions.todo { todoActionIds = page.items.map(\.id) }
        if let page = actions.done { doneActionIds = page.items.map(\.id) }
    }

    /// 해볼 것과 해본 것 3줄씩. `GET /actions`는 상태 하나만 받는다.
    /// 받은 해보기는 `DataStore`가 이 책의 것으로 넣는다.
    private static func fetchActions(
        store: DataStore, bookId: String
    ) async -> (todo: ActionPage?, done: ActionPage?) {
        async let todo = try? store.loadActions(status: .todo, bookId: bookId, cursor: nil, limit: previewCount)
        async let done = try? store.loadActions(status: .done, bookId: bookId, cursor: nil, limit: previewCount)
        return (await todo, await done)
    }

    private nonisolated static func fetch<T: Sendable>(
        _ body: @Sendable () async throws -> T
    ) async -> Result<T, any Error> {
        do {
            return .success(try await body())
        } catch {
            return .failure(error)
        }
    }

    // MARK: 더 보기 메뉴

    var menuStatusTitle: String {
        book?.status == .finished
            ? String(localized: .bookDetailMenuMarkReading) : String(localized: .bookDetailMenuMarkFinished)
    }

    /// 상태 바꾸기 항목의 SF Symbol. 다 읽음으로 표시는 체크, 다시 읽는 중으로는 되돌림 화살표(SEO-231).
    var menuStatusIcon: String {
        book?.status == .finished ? "arrow.uturn.backward.circle" : "checkmark.circle"
    }

    /// 요청 중에는 메뉴의 고치기·상태·지우기를 끈다(두 요청이 겹치지 않게).
    var isMenuEnabled: Bool { phase == .loaded && !isBusy }

    private var isBusy: Bool { isSaving || isChangingStatus || isDeleting || isStarting }

    /// "다 읽음으로 표시" 또는 "다시 읽는 중으로". `PATCH {status}`.
    func toggleBookStatus() async {
        guard let book, !isBusy else { return }
        isChangingStatus = true
        statusError = nil
        deleteError = nil
        defer { isChangingStatus = false }
        let target: BookStatus = book.status == .finished ? .reading : .finished
        do {
            // 응답으로 `DataStore`를 고친다. 앞서 시작한 다시 받기가 늦게 와도 덮지 않는다.
            _ = try await store.updateBook(id: id, title: nil, author: .keep, status: target)
            onBookChanged()
        } catch {
            statusError = ErrorText.message(for: error, failed: .change)
        }
    }

    // MARK: 고치기 시트

    private var trimmedEditTitle: String { editTitle.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedEditAuthor: String { editAuthor.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedEditPublisher: String { editPublisher.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 책 추가 시트와 같은 규칙: 제목은 앞뒤 공백을 지우고 1자 이상, 두 칸 모두 상한 이하.
    /// 고치기라서 제목이나 저자 중 하나는 처음 값과 달라야 한다.
    var canSaveEdit: Bool {
        guard isEditSheetPresented, !isBusy, !trimmedEditTitle.isEmpty else { return false }
        guard
            editPicked != nil || trimmedEditTitle != initialEditTitle || trimmedEditAuthor != initialEditAuthor
                || trimmedEditPublisher != initialEditPublisher
        else { return false }
        if let titleMaxLength, trimmedEditTitle.count > titleMaxLength { return false }
        if let authorMaxLength, trimmedEditAuthor.count > authorMaxLength { return false }
        return true
    }

    /// 제목 칸 아래 `"<글자 수> / <최대>"`. 상한을 받지 못했으면 nil.
    var editTitleCounterText: String? {
        titleMaxLength.map { "\(trimmedEditTitle.count) / \($0)" }
    }

    /// 저자 칸 아래 `"<글자 수> / <최대>"`. 상한을 받지 못했으면 nil.
    var editAuthorCounterText: String? {
        authorMaxLength.map { "\(trimmedEditAuthor.count) / \($0)" }
    }

    /// 제목이 상한을 넘었는지. 글자 수를 경고색으로 보인다.
    var isEditTitleOverLimit: Bool { titleMaxLength.map { trimmedEditTitle.count > $0 } ?? false }

    /// 저자가 상한을 넘었는지.
    var isEditAuthorOverLimit: Bool { authorMaxLength.map { trimmedEditAuthor.count > $0 } ?? false }

    func startEditing() {
        guard let book, phase == .loaded else { return }
        editTitle = book.title
        editAuthor = book.author ?? ""
        editPublisher = book.publisher ?? ""
        initialEditPublisher = editPublisher.trimmingCharacters(in: .whitespacesAndNewlines)
        initialEditTitle = editTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        initialEditAuthor = editAuthor.trimmingCharacters(in: .whitespacesAndNewlines)
        editTitleError = nil
        editError = nil
        editPicked = nil
        editSearch?.clear()
        isEditSheetPresented = true
    }

    /// 고치기 시트 제목 칸 옆 표지. 고른 책이 있으면 그 표지, 없으면 지금 표지.
    var editCoverURL: URL? { editPicked?.coverUrl ?? (editPicked == nil ? book?.coverUrl : nil) }

    /// 고치기 시트의 검색 버튼(키보드 검색). 제목 칸의 말로 찾는다.
    func searchForEdit() async {
        await editSearch?.search(editTitle)
    }

    /// 고치기 시트에서 찾은 책을 고른다. 제목과 저자를 채우고, 저장하면 표지도 바뀐다.
    func pickForEdit(_ found: FoundBook) {
        editPicked = found
        editTitle = found.title
        editAuthor = found.authors.joined(separator: ", ")
        editPublisher = found.publisher ?? ""
        editSearch?.clear()
    }

    func cancelEditing() {
        isEditSheetPresented = false
    }

    /// `PATCH {title, author}`. 저자가 비면 `author: null`로 지운다. 찾은 책을 골랐으면 표지 칸도 함께 보낸다.
    func saveEdit() async {
        guard canSaveEdit else { return }
        let author: BookAuthorChange = trimmedEditAuthor.isEmpty ? .clear : .set(trimmedEditAuthor)
        // 출판사는 바뀌었을 때만 보낸다. 고른 책이 있으면 그 책의 것(고쳤으면 고친 것)을 보낸다.
        let publisher: BookTextChange =
            editPicked == nil && trimmedEditPublisher == initialEditPublisher
            ? .keep : (trimmedEditPublisher.isEmpty ? .clear : .set(trimmedEditPublisher))
        isSaving = true
        editTitleError = nil
        editError = nil
        defer { isSaving = false }
        do {
            // 응답으로 `DataStore`를 고쳐 서재와 내 문장의 책 제목이 다시 받지 않고 바뀐다.
            _ = try await store.updateBook(
                id: id, title: trimmedEditTitle, author: author, status: nil, found: editPicked, publisher: publisher)
            isEditSheetPresented = false
            statusError = nil
            deleteError = nil
            onBookChanged()
        } catch  where ServerErrorCode(error) == .bookDuplicate {
            // 제목 칸 아래에 보인다.
            editTitleError = ErrorText.message(for: error, on: .bookEdit)
        } catch {
            editError = ErrorText.message(for: error, failed: .edit)
        }
    }

    // MARK: 지우기

    let deleteConfirmTitle = String(localized: .bookDetailDeleteConfirmTitle)
    let deleteConfirmMessage = String(localized: .bookDetailDeleteConfirmMessage)

    func startDelete() {
        guard phase == .loaded, !isBusy else { return }
        deleteError = nil
        statusError = nil
        isDeleteConfirmPresented = true
    }

    func cancelDelete() {
        isDeleteConfirmPresented = false
    }

    /// 확인의 "지우기". 요청 중에 다시 불러도 `DELETE`는 한 번만 간다.
    func confirmDelete() async {
        isDeleteConfirmPresented = false
        // 저장·상태 바꾸기·지우기 중이면 보내지 않는다. 겹친 지우기도 여기서 한 번으로 막힌다.
        guard !isBusy else { return }
        isDeleting = true
        defer { isDeleting = false }
        do {
            // 204·404면 `DataStore`가 책과 그 책의 문장을 함께 뺀다. 404(이미 없는 책)도 지운 것으로 본다.
            try await store.deleteBook(id: id)
            onBookChanged()
            onDeleted()
        } catch  where ServerErrorCode(error) == .bookHasOpenSession {
            openSessionAlert = Alert(
                title: String(localized: .bookDetailDeleteOpenSessionTitle),
                message: ErrorText.message(for: error, on: .bookDelete))
        } catch {
            deleteError = ErrorText.message(for: error, failed: .delete)
        }
    }

    func dismissAlert() {
        openSessionAlert = nil
    }

    // MARK: 독서 시작 (LIB-07)

    /// 다 읽은 책은 "다시 읽기 시작". 서버가 시작하며 책을 읽는 중으로 돌린다(SES-01).
    var startReadingTitle: String {
        book?.status == .finished ? String(localized: .bookDetailStartAgain) : String(localized: .bookDetailStartNew)
    }

    /// 책을 불러왔고 다른 요청(고치기, 상태 바꾸기, 지우기, 시작)이 돌지 않을 때.
    var canStartReading: Bool { phase == .loaded && !isBusy }

    /// 책 고르기 없이 이 책으로 `POST /sessions`. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func startReading() async {
        guard canStartReading else { return }
        isStarting = true
        defer { isStarting = false }
        startReadingError = nil
        statusError = nil
        deleteError = nil
        do {
            let session = try await sessionStartAPI.startSession(bookId: id)
            presentSession(.reading(sessionId: session.id))
        } catch SessionStartError.alreadyOpen(let sessionId) {
            // 다른 기기에서 연 세션. 책 고르기 시트처럼 그 세션을 연다.
            presentSession(.reading(sessionId: sessionId))
        } catch APIError.server(status: 404, _, _) {
            phase = .notFound
        } catch {
            startReadingError = ErrorText.message(for: error)
        }
    }

    /// 세션 화면이 닫혔을 때. 다 읽은 책이 읽는 중으로 바뀌었을 수 있어 다시 부른다.
    func sessionDidClose() async {
        guard book != nil else { return }
        await load()
    }

    // MARK: 이동

    func selectHighlight(id: String) {
        openRoute(.highlight(id))
    }

    func selectAction(id: String) {
        openRoute(.action(id))
    }
}
