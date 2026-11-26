import APIClient
import Foundation
import Observation

/// S13이 문장을 고치거나 지웠다. 목록과 서재가 받아 맞춘다.
enum HighlightChange: Equatable, Sendable {
    case edited(id: String, text: String, page: Int?)
    case deleted(id: String)
}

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
        /// "문장 고치기". 늘 맨 위.
        case editText
        case changePage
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
    private(set) var phase: Phase = .loading
    private(set) var photoState: PhotoState = .idle
    /// "원본"으로 연 사진 보기.
    var isPhotoViewerPresented = false
    /// "문장 고치기" 시트와 입력.
    var isEditSheetPresented = false
    var editText = ""
    /// 저장 실패 문구. 입력 아래에 보인다.
    private(set) var editError: String?
    private(set) var isSavingEdit = false
    private(set) var detail: HighlightDetail?
    private var similarItems: [SimilarHighlight] = []
    private var hasAppeared = false
    /// 마지막으로 시작한 불러오기 번호. 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
    private var loadNumber = 0

    private let detailAPI: any HighlightDetailAPI
    private let photoLoader: PhotoImageLoader?
    private let editAPI: any HighlightEditAPI
    private let editMaxLength: Int?
    private let onChange: @MainActor (HighlightChange) -> Void
    private let photosAPI: any PhotosAPI
    private let onDismiss: @MainActor () -> Void

    /// 쪽수 고치기 알림과 입력.
    var isPageAlertPresented = false
    var pageText = ""
    /// 쪽수 저장 실패 알림.
    var isPageErrorPresented = false
    private(set) var pageError: String?
    private var isSavingPage = false

    /// 지우기 확인 알림.
    var isDeleteConfirmPresented = false
    /// 지우기 실패 알림.
    var isDeleteErrorPresented = false
    private(set) var deleteError: String?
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
        detailAPI: any HighlightDetailAPI,
        openHighlight: @escaping @MainActor (HighlightRoute) -> Void = { _ in },
        onSelectAction: (@MainActor (String) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        photoLoader: PhotoImageLoader? = nil,
        editAPI: any HighlightEditAPI = NoHighlightEditAPI(),
        editMaxLength: Int? = nil,
        onChange: @escaping @MainActor (HighlightChange) -> Void = { _ in },
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        onDismiss: @escaping @MainActor () -> Void = {}
    ) {
        self.id = id
        self.detailAPI = detailAPI
        self.photoLoader = photoLoader
        self.editAPI = editAPI
        self.editMaxLength = editMaxLength
        self.onChange = onChange
        self.photosAPI = photosAPI
        self.onDismiss = onDismiss
        self.openHighlight = openHighlight
        self.onSelectAction = onSelectAction
        self.now = now
        self.timeZone = timeZone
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

    var menuItems: [MenuItem] {
        hasPhoto ? [.editText, .changePage, .delete] : [.editText, .delete]
    }

    var actions: [ActionRow] {
        (detail?.actions ?? []).map { ActionRow(id: $0.id, content: $0.content, isDone: $0.isDone) }
    }

    var similar: [SimilarRow] {
        let bookId = detail?.book?.id
        return similarItems.prefix(Self.similarLimit).map { item in
            SimilarRow(id: item.id, text: item.text, source: Self.similarSource(item, currentBookId: bookId))
        }
    }

    var canSelectAction: Bool { onSelectAction != nil }

    /// "저장"이 켜지는지. 앞뒤 공백을 지운 글이 1자 이상, 상한(Character) 이하, 지금 글과 다르고 요청 중이 아닐 때.
    var canSaveEdit: Bool {
        guard !isSavingEdit, let current = detail?.text else { return false }
        let text = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text != current else { return false }
        if let editMaxLength, text.count > editMaxLength { return false }
        return true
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
        await load()
    }

    /// 불러오지 못함의 "다시 해 보기".
    func retry() async {
        await load()
    }

    /// 다른 화면이 문장, 해보기, 책을 바꿨다(`AppModel.publish`). 이 문장의 본문, 쪽수, 책 제목, 해보기 줄,
    /// 연관 있는 문장이 바뀌었을 수 있어 조용히 다시 받는다. 받는 동안 지금 내용을 그대로 둔다.
    func dataDidChange() async {
        guard hasAppeared, phase != .deleted, !isDeleting else { return }
        await load(showsLoading: false)
    }

    /// 메뉴 "문장 고치기". 지금 글을 넣고 시트를 연다.
    func startEdit() {
        guard let detail else { return }
        editText = detail.text
        editError = nil
        isEditSheetPresented = true
    }

    /// 문장 고치기 "저장". 요청 중에는 다시 보내지 않는다(위험: 중복).
    func saveEdit() async {
        guard canSaveEdit else { return }
        isSavingEdit = true
        defer { isSavingEdit = false }
        let text = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        editError = nil
        do {
            let updated = try await edit(text: text, method: .manual)
            applyEdited(updated)
            isEditSheetPresented = false
        } catch {
            editError = Self.saveErrorMessage(error)
        }
    }

    /// 화면의 `.task`가 취소돼도 보낸 고치기는 끝까지 받는다.
    private func edit(text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        let editAPI = editAPI
        let id = id
        return try await Task { try await editAPI.edit(id: id, text: text, method: method) }.value
    }

    private func applyEdited(_ updated: HighlightDetail) {
        // 앞서 시작한 다시 받기가 늦게 와서 고친 글을 덮지 않게 한다.
        loadNumber += 1
        detail = updated
        onChange(.edited(id: updated.id, text: updated.text, page: updated.page))
    }

    /// 고치기 저장 실패 문구. 422는 서버 `message`.
    static func saveErrorMessage(_ error: any Error) -> String {
        switch error {
        case APIError.server(status: 422, _, let message): message
        default: ErrorText.message(for: error, failed: .save)
        }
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

    /// 메뉴 "쪽수 고치기". 지금 쪽수를 넣고 알림을 연다.
    func startPageEdit() {
        guard let detail, detail.photoId != nil else { return }
        pageText = detail.page.map(String.init) ?? ""
        isPageAlertPresented = true
    }

    /// 알림 "저장"이 켜지는지. 요청 중이 아니고, 빈 글 또는 1~9999이며, 지금 쪽수와 다를 때.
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

    /// 알림 "저장". 비우면 쪽수를 지운다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func savePage() async {
        guard canSavePage, let detail, let photoId = detail.photoId else { return }
        let text = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
        let page = text.isEmpty ? nil : Int(text)
        isSavingPage = true
        defer { isSavingPage = false }
        let photosAPI = photosAPI
        let result = await Task { try await photosAPI.changePageNumber(photoId: photoId, page: page) }.result
        switch result {
        case .success(let saved):
            guard var current = self.detail else { return }
            current.page = saved
            loadNumber += 1
            self.detail = current
            onChange(.edited(id: current.id, text: current.text, page: saved))
        case .failure(let error):
            showPageError(Self.pageErrorMessage(error))
        }
    }

    private func showPageError(_ message: String) {
        pageError = message
        isPageErrorPresented = true
    }

    static func pageErrorMessage(_ error: any Error) -> String {
        switch error {
        case APIError.server(status: 422, _, let message): message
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

    /// 확인 알림 "지우기". 204·404면 목록에 알리고 S13을 닫는다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func confirmDelete() async {
        guard !isDeleting else { return }
        isDeleting = true
        defer { isDeleting = false }
        isDeleteConfirmPresented = false
        let editAPI = editAPI
        let id = id
        let result = await Task { try await editAPI.delete(id: id) }.result
        switch result {
        case .success, .failure(APIError.server(status: 404, _, _)):
            onChange(.deleted(id: id))
            onDismiss()
        case .failure:
            deleteError = String(localized: .highlightDeleteFailed)
            isDeleteErrorPresented = true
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
        if showsLoading || detail == nil { phase = .loading }
        let detailAPI = detailAPI
        let id = id
        // 화면의 `.task`가 취소돼도 받던 것을 끝까지 받는다.
        let task = Task {
            async let detail = Result { try await detailAPI.detail(id: id) }
            async let similar = Result { try await detailAPI.similar(id: id) }
            return await (detail, similar)
        }
        let (detailResult, similarResult) = await task.value
        // 늦게 온 앞 응답이 새 결과를 덮지 않게 한다.
        guard number == loadNumber else { return }
        switch detailResult {
        case .success(let detail):
            self.detail = detail
            similarItems = (try? similarResult.get()) ?? []
            phase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            detail = nil
            similarItems = []
            phase = .deleted
        case .failure:
            if !showsLoading, detail != nil {
                phase = .loaded
                return
            }
            detail = nil
            similarItems = []
            phase = .failed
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

/// 고치기 API가 없는 자리(미리 보기, 읽기만 보는 테스트).
struct NoHighlightEditAPI: HighlightEditAPI {
    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        throw APIError.unexpected(status: 0)
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        throw APIError.unexpected(status: 0)
    }

    func delete(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

/// 문장 상세 API가 없는 자리(미리 보기, 다른 화면만 보는 테스트).
struct NoHighlightDetailAPI: HighlightDetailAPI {
    func detail(id: String) async throws -> HighlightDetail {
        throw APIError.unexpected(status: 0)
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        throw APIError.unexpected(status: 0)
    }
}
