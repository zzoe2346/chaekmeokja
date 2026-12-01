import APIClient
import DesignSystem
import Foundation
import Observation

/// 문장 상세(S13) 화면 모델. 모양은 `v2-HighlightDetail`, `v2-HighlightMenu` 보드.
@MainActor
@Observable
final class HighlightDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        /// 상세가 404. 지운 문장이다.
        case deleted
        case failed
    }

    enum MenuItem: Equatable {
        /// "문장 고치기". 늘 맨 위. 사진 있는 문장은 고치기 시트에 쪽수 줄이 있다(SEO-233).
        case editText
        case delete
    }

    struct ActionRow: Equatable, Identifiable {
        let id: String
        let content: String
        let isDone: Bool
    }

    struct SimilarRow: Equatable, Identifiable {
        let id: String
        let text: String
        /// "같은 책, 171쪽", "다른 책 제목, 48쪽", 쪽수가 없으면 앞쪽만.
        let source: String
    }

    /// 원본 사진 받기 상태. 작은 그림과 사진 보기가 같이 쓴다.
    enum PhotoState: Equatable {
        case idle
        case loading
        case loaded(Data)
        case failed
    }

    let id: String
    /// 받은 단계. 받은 뒤 다른 화면(책 지우기 등)이 이 문장을 지우면 `phase`가 `.deleted`가 된다.
    private var loadPhase: Phase = .loading
    var phase: Phase {
        // 내가 지우는 동안과 닫히는 동안에는 휴지통 빈 상태로 바꾸지 않는다.
        if isRemoving { return .loaded }
        return loadPhase == .loaded && store.isHighlightDeleted(id: id) ? .deleted : loadPhase
    }
    private(set) var photoState: PhotoState = .idle
    /// "원본"으로 연 사진 보기.
    var isPhotoViewerPresented = false
    /// "문장 고치기" 시트와 입력.
    var isEditSheetPresented = false
    var editText = ""
    /// 저장 실패 문구. 입력 아래에 보인다.
    private(set) var editError: String?
    private(set) var isSavingEdit = false
    /// 문장 상세. `DataStore`에서 읽어, 다른 화면이 고치면 바로 바뀐다. 불러오지 못함·지움이면 nil.
    /// 지우기를 누른 뒤에는 응답 전이라도 nil이다(본문이 먼저 빠지고, 실패하면 돌아온다).
    var detail: HighlightDetail? { showsDetail && !isRemoving ? store.highlightDetail(id: id) : nil }
    /// 지우기를 눌러 본문을 먼저 뺀 상태. 실패하면 풀고, 성공하면 닫힐 때까지 둔다(ADR 0039: 화면 모델 안에서만).
    private var isRemoving = false
    /// 마지막 불러오기가 실패했으면 false. 그때는 `DataStore`에 남은 값을 보이지 않는다.
    private var showsDetail = true
    private var similarItems: [SimilarHighlight] = []
    private var hasAppeared = false
    /// 마지막으로 시작한 불러오기 번호. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let store: DataStore
    private let photoLoader: PhotoImageLoader?
    private let editMaxLength: Int?
    private let photosAPI: any PhotosAPI
    private let onDismiss: @MainActor () -> Void
    /// "내 감상" 칸(SEO-207). 보이는 값과 저장은 `HighlightDetailModel+Feeling.swift`.
    let feelingEditor: FeelingEditor

    /// 고치기 시트의 쪽수 줄 입력(SEO-233). 사진 있는 문장만 줄이 보인다.
    var pageText = ""
    /// 쪽수 저장 실패. 고치기 시트의 쪽수 줄 아래 `DSInlineError`로 보인다(SEO-233).
    private(set) var pageError: String?
    var isPageErrorPresented: Bool { pageError != nil }
    private var isSavingPage = false

    /// 지우기 확인 알림.
    var isDeleteConfirmPresented = false
    /// 지우기 실패. 내용 맨 위 `DSInlineError`로 보인다(SEO-230).
    private(set) var deleteError: String?
    var isDeleteErrorPresented: Bool { deleteError != nil }
    private(set) var isDeleting = false

    static var deleteConfirmTitle: String { String(localized: .highlightDeleteConfirmTitle) }
    static var deleteConfirmMessage: String { String(localized: .highlightDeleteConfirmMessage) }
    private let openHighlight: @MainActor (HighlightRoute) -> Void
    private let onSelectAction: (@MainActor (String) -> Void)?
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// 연관 있는 문장은 앞에서 3개까지 보인다.
    private static let similarLimit = 3

    /// - Parameters:
    ///   - openHighlight: 연관 있는 문장을 누를 때. 부르는 쪽 스택에 S13을 쌓는다.
    ///   - onSelectAction: 해보기 줄을 누를 때(해보기 `id`). nil이면 누를 수 없다.
    init(
        id: String,
        store: DataStore,
        openHighlight: @escaping @MainActor (HighlightRoute) -> Void = { _ in },
        onSelectAction: (@MainActor (String) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        photoLoader: PhotoImageLoader? = nil,
        editMaxLength: Int? = nil,
        feelingMemoMaxLength: Int? = nil,
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        onDismiss: @escaping @MainActor () -> Void = {}
    ) {
        self.id = id
        self.store = store
        self.photoLoader = photoLoader
        self.editMaxLength = editMaxLength
        self.feelingEditor = FeelingEditor(highlightId: id, store: store, memoMaxLength: feelingMemoMaxLength)
        self.photosAPI = photosAPI
        self.onDismiss = onDismiss
        self.openHighlight = openHighlight
        self.onSelectAction = onSelectAction
        self.now = now
        self.timeZone = timeZone
        // 앞서 받은 상세가 있으면 불러오는 중 없이 바로 그리고, 보인 뒤 조용히 새로 받는다.
        if store.highlightDetail(id: id) != nil { loadPhase = .loaded }
    }

    // MARK: 보이는 값

    var statusMessage: String? {
        switch phase {
        case .deleted: String(localized: .highlightStatusDeleted)
        case .failed: String(localized: .highlightStatusFailed)
        case .loading, .loaded: nil
        }
    }

    var bookTitle: String? { detail?.book?.title }

    /// 출처 줄 "책 제목, 132쪽". 쪽수가 없으면 책 제목만, 책이 없으면 nil.
    var sourceLine: String? {
        guard let title = bookTitle else { return nil }
        guard let page = detail?.page else { return title }
        return String(localized: .highlightSourceLine(title, String(page)))
    }

    /// 출처 줄 오른쪽 날짜 "10월 24일". 해가 다르면 연도를 붙인다.
    var dateLine: String? {
        guard let detail else { return nil }
        return Self.dateText(detail.savedAt, now: now(), timeZone: timeZone)
    }

    var hasPhoto: Bool { detail?.photoId != nil }

    /// 쪽수 고치기는 메뉴가 아니라 문장 고치기 시트의 쪽수 줄이다(SEO-233).
    var menuItems: [MenuItem] { [.editText, .delete] }

    /// 고치기 시트에 쪽수 줄을 보이는지. 쪽수는 사진에 달려 있어(`PATCH /photos/{photoId}`) 사진 있는 문장만.
    var showsPageField: Bool { hasPhoto }

    /// 쪽수 줄 아래 안내.
    var pageHints: [String] {
        [String(localized: .highlightPageHintEmpty), String(localized: .highlightPageHintSamePhoto)]
    }

    var actions: [ActionRow] {
        (detail?.actions ?? []).map { ActionRow(id: $0.id, content: $0.content, isDone: $0.isDone) }
    }

    var similar: [SimilarRow] {
        let bookId = detail?.book?.id
        // 다른 화면에서 고치거나 지웠으면 `DataStore`의 값을 따른다(다시 받지 않는다).
        return similarItems.filter { !store.isHighlightDeleted(id: $0.id) }.prefix(Self.similarLimit).map { item in
            SimilarRow(
                id: item.id, text: store.highlight(id: item.id)?.text ?? item.text,
                source: Self.similarSource(item, currentBookId: bookId))
        }
    }

    var canSelectAction: Bool { onSelectAction != nil }

    /// "저장"이 켜지는지. 요청 중이 아니고, 앞뒤 공백을 지운 글이 1자 이상·상한(Character) 이하이고,
    /// 쪽수 줄이 있으면 쪽수가 빈 글 또는 1~9999이며, 글이나 쪽수 중 하나가 지금과 다를 때.
    var canSaveEdit: Bool {
        guard !isSavingEdit, !isSavingPage, let current = detail?.text else { return false }
        let text = trimmedEditText
        guard !text.isEmpty else { return false }
        if let editMaxLength, text.count > editMaxLength { return false }
        if isEditingPage, !ReviewModel.isValidPageNumber(trimmedPageText) { return false }
        return text != current || isPageChanged
    }

    /// 시트에 아직 저장하지 않은 것이 있는지. 취소를 누르면 버릴지 묻는다.
    var hasUnsavedEdit: Bool {
        guard let detail else { return false }
        return trimmedEditText != detail.text || isPageChanged
    }

    /// 고치기 시트가 쪽수 줄과 함께 열려 있는지.
    private var isEditingPage: Bool { isEditSheetPresented && showsPageField }

    private var trimmedPageText: String { pageText.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 쪽수 줄의 값이 지금 쪽수와 다른지. 글이 아니라 값으로 견준다("0132"는 132와 같다).
    private var isPageChanged: Bool {
        guard isEditingPage, let detail else { return false }
        let text = trimmedPageText
        return (text.isEmpty ? nil : Int(text)) != detail.page
    }

    /// 칸 아래 `"<글자 수> / <최대>"`. 앞뒤 공백을 지운 `Character` 수. 상한을 받지 못했으면 nil.
    var editCounterText: String? {
        editMaxLength.map { "\(trimmedEditText.count) / \($0)" }
    }

    /// 글이 상한을 넘었는지. 글자 수를 경고색으로 보인다.
    var isEditOverLimit: Bool { editMaxLength.map { trimmedEditText.count > $0 } ?? false }

    private var trimmedEditText: String { editText.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// 사진을 받지 못했을 때 사진 보기 문구.
    var photoErrorMessage: String? {
        photoState == .failed ? String(localized: .highlightPhotoFailed) : nil
    }

    static func similarSource(_ item: SimilarHighlight, currentBookId: String?) -> String {
        let book: String
        if let bookId = item.bookId, bookId == currentBookId {
            book = String(localized: .highlightSimilarSameBook)
        } else {
            book = item.bookTitle ?? String(localized: .highlightSimilarDeletedBook)
        }
        guard let page = item.page else { return book }
        return String(localized: .highlightSourceLine(book, String(page)))
    }

    /// "10월 24일", 해가 다르면 "2025년 10월 24일". 사용자 기기 시간대로.
    static func dateText(_ date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        if parts.year == calendar.component(.year, from: now) {
            return String(localized: .highlightDateMonthDay(month, day))
        }
        return String(localized: .highlightDateFull(String(parts.year ?? 0), month, day))
    }

    // MARK: 동작

    /// 들어올 때. 상세와 연관 있는 문장을 함께 부른다.
    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        await load(showsLoading: loadPhase != .loaded)
    }

    /// 불러오지 못함의 "다시 해 보기".
    func retry() async {
        await load()
    }

    /// 메뉴 "문장 고치기". 지금 글과 쪽수를 넣고 시트를 연다.
    func startEdit() {
        guard let detail else { return }
        editText = detail.text
        pageText = detail.page.map(String.init) ?? ""
        editError = nil
        pageError = nil
        isEditSheetPresented = true
    }

    /// 문장 고치기 "저장". 바뀐 글을 먼저, 바뀐 쪽수를 다음에 보낸다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    /// 쪽수만 실패하면 고친 글은 저장된 채 시트를 열어 두고 쪽수 줄 아래에 문구를 보인다.
    func saveEdit() async {
        guard canSaveEdit, let current = detail else { return }
        isSavingEdit = true
        defer { isSavingEdit = false }
        let text = trimmedEditText
        let page = isPageChanged ? (trimmedPageText.isEmpty ? nil : Int(trimmedPageText)) : current.page
        let sendsPage = isPageChanged
        editError = nil
        pageError = nil
        if text != current.text {
            do {
                _ = try await edit(text: text, method: .manual)
                didSaveEdit()
            } catch {
                editError = Self.saveErrorMessage(error)
                return
            }
        }
        if sendsPage, let photoId = current.photoId {
            guard await sendPage(page, photoId: photoId) else { return }
        }
        isEditSheetPresented = false
    }

    /// `DataStore`가 응답으로 바로 고친다. 화면의 `.task`가 취소돼도 보낸 고치기는 끝까지 받는다.
    private func edit(text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        try await store.editHighlight(id: id, text: text, method: method)
    }

    private func didSaveEdit() {
        // 앞서 시작한 다시 받기가 늦게 와서 화면 상태를 바꾸지 않게 한다.
        loadNumber += 1
        showsDetail = true
    }

    /// 고치기 저장 실패 문구.
    static func saveErrorMessage(_ error: any Error) -> String {
        ErrorText.message(for: error, failed: .save)
    }

    /// "원본" 누름. 사진 보기를 열고 그림을 받는다(받은 그림은 메모리 캐시에서).
    func openPhoto() async {
        guard hasPhoto else { return }
        isPhotoViewerPresented = true
        await loadPhoto()
    }

    func closePhoto() {
        isPhotoViewerPresented = false
    }

    /// 사진 보기의 "다시 해 보기".
    func retryPhoto() async {
        await loadPhoto()
    }

    /// 책 줄의 작은 그림.
    func loadThumbnail() async {
        await loadPhoto()
    }

    private func loadPhoto() async {
        guard let photoId = detail?.photoId else { return }
        guard let photoLoader else {
            photoState = .failed
            return
        }
        switch photoState {
        case .loading, .loaded: return
        case .idle, .failed: break
        }
        photoState = .loading
        do {
            // 화면의 `.task`가 취소돼도 받던 그림은 끝까지 받는다.
            let data = try await Task { try await photoLoader.image(photoId: photoId) }.value
            photoState = .loaded(data)
        } catch {
            photoState = .failed
        }
    }

    // MARK: 쪽수 고치기

    /// 쪽수부터 고치기. 메뉴 "쪽수 고치기"는 없어졌고 문장 고치기 시트의 쪽수 줄이 맡는다(SEO-233).
    func startPageEdit() {
        guard let detail, detail.photoId != nil else { return }
        startEdit()
    }

    /// 쪽수만 "저장"이 켜지는지. 요청 중이 아니고, 빈 글 또는 1~9999이며, 지금 쪽수와 다를 때.
    /// 범위는 원본 보기(S08)와 같은 `ReviewModel.isValidPageNumber`로 본다.
    var canSavePage: Bool {
        guard !isSavingPage, let detail, detail.photoId != nil else { return false }
        let text = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard ReviewModel.isValidPageNumber(text) else { return false }
        // 글이 아니라 값으로 견준다("0132"는 132와 같다).
        return (text.isEmpty ? nil : Int(text)) != detail.page
    }

    /// 더 보기 메뉴. 고치기·쪽수·지우기 요청 중에는 꺼진다.
    var isMenuEnabled: Bool { !isSavingEdit && !isSavingPage && !isDeleting }

    /// 쪽수만 "저장". 비우면 쪽수를 지운다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func savePage() async {
        guard canSavePage, let detail, let photoId = detail.photoId else { return }
        let text = trimmedPageText
        _ = await sendPage(text.isEmpty ? nil : Int(text), photoId: photoId)
    }

    /// `PATCH /photos/{photoId}`. 성공하면 `DataStore`의 쪽수를 고치고 true, 실패하면 `pageError`를 두고 false.
    private func sendPage(_ page: Int?, photoId: String) async -> Bool {
        pageError = nil
        isSavingPage = true
        defer { isSavingPage = false }
        let photosAPI = photosAPI
        let result = await Task { try await photosAPI.changePageNumber(photoId: photoId, page: page) }.result
        switch result {
        case .success(let saved):
            guard let current = self.detail else { return true }
            loadNumber += 1
            store.updateHighlightPage(id: current.id, page: saved)
            return true
        case .failure(let error):
            showPageError(Self.pageErrorMessage(error))
            return false
        }
    }

    private func showPageError(_ message: String) {
        deleteError = nil
        pageError = message
    }

    static func pageErrorMessage(_ error: any Error) -> String {
        switch error {
        case APIError.server(status: 409, _, _): String(localized: .highlightPageConflict)
        default: ErrorText.message(for: error, failed: .save)
        }
    }

    // MARK: 지우기

    /// 메뉴 "문장 지우기". 확인 알림을 연다.
    func startDelete() {
        guard detail != nil else { return }
        isDeleteConfirmPresented = true
    }

    func cancelDelete() {
        isDeleteConfirmPresented = false
    }

    /// 확인 알림 "지우기". 204·404면 `DataStore`에서 빠지고 S13을 닫는다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func confirmDelete() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        isDeleteConfirmPresented = false
        deleteError = nil
        pageError = nil
        // 응답을 기다리지 않고 본문을 먼저 뺀다. `DataStore`는 응답으로만 고친다(ADR 0038).
        DSMotion.perform { isRemoving = true }
        do {
            try await store.deleteHighlight(id: id)
            onDismiss()
        } catch {
            DSMotion.perform { isRemoving = false }
            deleteError = ErrorText.message(for: error, failed: .delete)
        }
    }

    func selectAction(id: String) {
        onSelectAction?(id)
    }

    func selectSimilar(id: String) {
        openHighlight(HighlightRoute(highlightId: id))
    }

    /// - Parameter showsLoading: false면 받는 동안 지금 내용을 두고, 실패해도 지금 내용을 둔다(다른 화면이 바꾼 뒤 다시 받기).
    private func load(showsLoading: Bool = true) async {
        loadNumber += 1
        let number = loadNumber
        if showsLoading || detail == nil { loadPhase = .loading }
        let store = store
        let id = id
        // 화면의 `.task`가 취소돼도 받던 것을 끝까지 받는다(`DataStore`가 요청을 제 Task에서 돌린다).
        async let detailFetch = Result { try await store.loadHighlight(id: id) }
        async let similarFetch = Result { try await store.loadSimilarHighlights(id: id) }
        let (detailResult, similarResult) = await (detailFetch, similarFetch)
        // 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
        guard number == loadNumber else { return }
        switch detailResult {
        case .success:
            showsDetail = true
            similarItems = (try? similarResult.get()) ?? []
            loadPhase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            showsDetail = false
            similarItems = []
            loadPhase = .deleted
        case .failure:
            if !showsLoading, detail != nil {
                loadPhase = .loaded
                return
            }
            showsDetail = false
            similarItems = []
            loadPhase = .failed
        }
    }
}

extension Result where Failure == any Error {
    /// 비동기 던지는 호출을 `Result`로.
    init(catching body: () async throws -> Success) async {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}
