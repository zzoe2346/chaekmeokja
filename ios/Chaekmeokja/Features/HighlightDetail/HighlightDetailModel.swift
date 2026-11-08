import APIClient
import Foundation
import Observation

/// S13이 문장을 고치거나 지웠다. 목록과 서재가 받아 맞춘다.
enum HighlightChange: Equatable, Sendable {
    case edited(id: String, text: String, page: Int?)
    case deleted(id: String)
}

/// 문장 상세로 가는 길. 문장 탭·서재·복습 카드의 `NavigationStack`이 쌓는다.
struct HighlightRoute: Hashable {
    let highlightId: String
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

    /// AI로 고치기 시트 상태.
    enum AIFixState: Equatable {
        case idle
        case loading
        /// 바뀐 곳과 AI가 고친 글.
        case suggestion(TextDiff.Result, String)
        case noChange
        case failed(String)
    }

    let id: String
    private(set) var phase: Phase = .loading
    private(set) var photoState: PhotoState = .idle
    /// "원본"으로 연 사진 보기.
    var isPhotoViewerPresented = false
    /// "직접 고치기" 시트와 입력.
    var isEditSheetPresented = false
    var editText = ""
    /// 저장 실패 문구. 입력 아래에 보인다.
    private(set) var editError: String?
    private var isSavingEdit = false
    /// "AI로 고치기" 시트.
    var isAIFixSheetPresented = false
    private(set) var aiFixState: AIFixState = .idle
    /// "적용" 실패 문구.
    private(set) var aiFixApplyError: String?
    private(set) var isApplyingAIFix = false
    /// ai-correction이 도는 중. 시트를 닫아도 요청은 돌고 하루 횟수를 센다.
    private var isRequestingAIFix = false
    private(set) var detail: HighlightDetail?
    private var similarItems: [SimilarHighlight] = []
    private var hasAppeared = false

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

    static let deleteConfirmTitle = "이 문장을 지울까요?"
    static let deleteConfirmMessage = "목록과 검색에서 빠져요. 이 문장에서 나온 해보기는 남고, 출처는 지운 문장으로 보여요."
    private let openHighlight: @MainActor (HighlightRoute) -> Void
    private let onSelectAction: (@MainActor (String) -> Void)?
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// 연관 있는 문장은 앞에서 3개까지 보인다(spec MY-04).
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
        case .deleted: "지운 문장이에요"
        case .failed: "문장을 불러오지 못했어요"
        case .loading, .loaded: nil
        }
    }

    var bookTitle: String? { detail?.book?.title }

    /// "132쪽, 10월 24일에 먹음". 쪽수가 없으면 날짜만, 해가 다르면 연도를 붙인다.
    var dateLine: String? {
        guard let detail else { return nil }
        let date = "\(Self.dateText(detail.savedAt, now: now(), timeZone: timeZone))에 먹음"
        guard let page = detail.page else { return date }
        return "\(page)쪽, \(date)"
    }

    var hasPhoto: Bool { detail?.photoId != nil }

    var menuItems: [MenuItem] {
        hasPhoto ? [.changePage, .delete] : [.delete]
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

    /// 사진을 받지 못했을 때 사진 보기 문구.
    var photoErrorMessage: String? {
        photoState == .failed ? "사진을 불러오지 못했어요" : nil
    }

    static func similarSource(_ item: SimilarHighlight, currentBookId: String?) -> String {
        let book: String
        if let bookId = item.bookId, bookId == currentBookId {
            book = "같은 책"
        } else {
            book = item.bookTitle ?? "지운 책"
        }
        guard let page = item.page else { return book }
        return "\(book), \(page)쪽"
    }

    /// "10월 24일", 해가 다르면 "2025년 10월 24일". 사용자 기기 시간대로.
    static func dateText(_ date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        if parts.year == calendar.component(.year, from: now) {
            return "\(month)월 \(day)일"
        }
        return "\(parts.year ?? 0)년 \(month)월 \(day)일"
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

    /// 결과 시트의 칩. 고칠 결과가 있을 때만.
    var aiFixChangeText: String? {
        guard case .suggestion(let diff, _) = aiFixState else { return nil }
        return "\(diff.changeCount)곳 바뀜"
    }

    /// "AI로 고치기". 시트를 열고 ai-correction을 한 번 부른다. 도는 중에는 다시 부르지 않는다(위험: 중복).
    func startAIFix() async {
        guard let detail else { return }
        isAIFixSheetPresented = true
        aiFixState = .loading
        aiFixApplyError = nil
        // 도는 중이면(시트를 닫았다 다시 연 경우 포함) 새로 부르지 않고 그 결과를 기다린다(위험: 중복).
        guard !isRequestingAIFix else { return }
        isRequestingAIFix = true
        defer { isRequestingAIFix = false }
        let editAPI = editAPI
        let id = id
        let task = Task { try await editAPI.aiCorrection(id: id) }
        let result = await task.result
        // 시트를 닫은 채면 늦은 결과를 버린다.
        guard isAIFixSheetPresented else { return }
        switch result {
        case .success(let correction) where correction.changed:
            aiFixState = .suggestion(TextDiff.compare(detail.text, correction.suggestedText), correction.suggestedText)
        case .success:
            aiFixState = .noChange
        case .failure(let error):
            aiFixState = .failed(Self.aiFixErrorMessage(error))
        }
    }

    /// 결과 시트 "적용". 직접 고치기와 같이 처리하되 `editMethod`는 "ai".
    func applyAIFix() async {
        guard case .suggestion(_, let suggestedText) = aiFixState, !isApplyingAIFix else { return }
        isApplyingAIFix = true
        defer { isApplyingAIFix = false }
        aiFixApplyError = nil
        do {
            let updated = try await edit(text: suggestedText, method: .ai)
            applyEdited(updated)
            closeAIFix()
        } catch {
            aiFixApplyError = Self.saveErrorMessage(error)
        }
    }

    /// "취소"와 "닫기". 저장하지 않는다. "적용"이 도는 중에는 닫지 않는다(결과를 알 수 없게 되므로).
    func cancelAIFix() {
        guard !isApplyingAIFix else { return }
        closeAIFix()
    }

    private func closeAIFix() {
        isAIFixSheetPresented = false
        aiFixState = .idle
        aiFixApplyError = nil
    }

    /// ai-correction 실패 문구. 서버 `message`가 아니라 spec 문구.
    static func aiFixErrorMessage(_ error: any Error) -> String {
        switch error {
        case APIError.server(status: 429, _, _): "오늘은 AI로 고치기를 다 썼어요. 내일 다시 해 주세요"
        case APIError.server(status: 503, _, _): "지금은 AI로 고칠 수 없어요. 잠시 뒤에 다시 해 주세요"
        case APIError.network: "인터넷에 연결되어 있지 않아요"
        default: "AI로 고치지 못했어요. 잠시 뒤에 다시 해 주세요"
        }
    }

    /// "직접 고치기". 지금 글을 넣고 시트를 연다.
    func startEdit() {
        guard let detail else { return }
        editText = detail.text
        editError = nil
        isEditSheetPresented = true
    }

    /// 직접 고치기 "저장". 요청 중에는 다시 보내지 않는다(위험: 중복).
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
        detail = updated
        onChange(.edited(id: updated.id, text: updated.text, page: updated.page))
    }

    /// 고치기 저장 실패 문구. 422는 서버 `message`.
    static func saveErrorMessage(_ error: any Error) -> String {
        switch error {
        case APIError.server(status: 422, _, let message): message
        case APIError.network: "인터넷에 연결되어 있지 않아요"
        default: "저장하지 못했어요. 다시 해 주세요"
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

    /// 알림 "저장". 비우면 쪽수를 지운다. 범위 검사는 서버가 한다. 요청 중에는 다시 보내지 않는다(위험: 중복).
    func savePage() async {
        guard !isSavingPage, let detail, let photoId = detail.photoId else { return }
        let text = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
        let page: Int?
        if text.isEmpty {
            page = nil
        } else if let number = Int(text) {
            page = number
        } else {
            showPageError("쪽수는 숫자로 적어 주세요")
            return
        }
        isSavingPage = true
        defer { isSavingPage = false }
        let photosAPI = photosAPI
        let result = await Task { try await photosAPI.changePageNumber(photoId: photoId, page: page) }.result
        switch result {
        case .success(let saved):
            guard var current = self.detail else { return }
            current.page = saved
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
        case APIError.server(status: 409, _, _): "지금은 쪽수를 고칠 수 없어요"
        case APIError.network: "인터넷에 연결되어 있지 않아요"
        default: "저장하지 못했어요. 다시 해 주세요"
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
            deleteError = "지우지 못했어요"
            isDeleteErrorPresented = true
        }
    }

    func selectAction(id: String) {
        onSelectAction?(id)
    }

    func selectSimilar(id: String) {
        openHighlight(HighlightRoute(highlightId: id))
    }

    private func load() async {
        phase = .loading
        let detailAPI = detailAPI
        let id = id
        // 화면의 `.task`가 취소돼도 받던 것을 끝까지 받는다.
        let task = Task {
            async let detail = Result { try await detailAPI.detail(id: id) }
            async let similar = Result { try await detailAPI.similar(id: id) }
            return await (detail, similar)
        }
        let (detailResult, similarResult) = await task.value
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
