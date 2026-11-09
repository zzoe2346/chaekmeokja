import APIClient
import Foundation
import Observation

enum ReviewLoadState: Equatable {
    case loading
    case loaded
    /// `v2-Offline` 모양.
    case offline
    /// `v2-LoadError` 모양.
    case failed
}

/// 사진 한 장의 고르기(spec "선택 규칙"). 서버 확정 규칙과 같은 모양.
struct PhotoSelection: Equatable {
    /// 겹치지 않는 범위, `start` 순.
    var ranges: [ReviewRange]
    var manualTexts: [String]
    var skipped: Bool

    /// 처음 값: `draft`가 있으면 그것, 없으면 표시 묶음마다 하나(추천은 넣지 않음).
    init(photo: ReviewPhoto) {
        if let draft = photo.draft {
            ranges = draft.selections.sorted { $0.start < $1.start }
            manualTexts = draft.manualTexts
            skipped = draft.skipped
        } else {
            ranges = photo.marked.map { ReviewRange(start: $0.start, end: $0.end) }.sorted { $0.start < $1.start }
            manualTexts = []
            skipped = false
        }
    }

    /// 남길 개수 = 선택 범위 수 + 직접 입력 수(P-REV-06).
    var keepCount: Int { ranges.count + manualTexts.count }
}

/// 되짚어 보기(S08) 화면 모델.
@MainActor
@Observable
final class ReviewModel {
    private(set) var loadState: ReviewLoadState = .loading
    /// 넘겨 볼 사진: 서버 사진 중 `registered`를 뺀 것, `shotOrder` 순.
    private(set) var photos: [ReviewPhoto] = []
    private(set) var index = 0
    private(set) var uploadBannerText: String?
    private(set) var progress: ReviewProgress?
    private(set) var message: String?

    let sessionId: String
    private let reviewAPI: any ReviewAPI
    private let photosAPI: any PhotosAPI
    private let imageLoader: PhotoImageLoader
    private let uploadQueue: UploadQueue?
    private let now: @MainActor () -> Date
    private let onClose: @MainActor () -> Void

    private var selections: [String: PhotoSelection] = [:]
    private var pendingUploads = 0
    private var etag: String?
    private var pollAfterMs: Int?
    private var lastFetchedAt: Date?
    private var isVisible = true
    private var isForeground = true
    private var isFetching = false

    init(
        sessionId: String,
        reviewAPI: any ReviewAPI,
        photosAPI: any PhotosAPI,
        imageLoader: PhotoImageLoader,
        uploadQueue: UploadQueue?,
        now: @escaping @MainActor () -> Date = { Date() },
        onClose: @escaping @MainActor () -> Void
    ) {
        self.sessionId = sessionId
        self.reviewAPI = reviewAPI
        self.photosAPI = photosAPI
        self.imageLoader = imageLoader
        self.uploadQueue = uploadQueue
        self.now = now
        self.onClose = onClose
    }

    // MARK: 보이는 값

    var loadMessage: String? {
        switch loadState {
        case .offline: "연결되면 되짚어 볼 수 있어요"
        case .failed: "불러오지 못했어요"
        case .loading, .loaded: nil
        }
    }

    var current: ReviewPhoto? {
        photos.indices.contains(index) ? photos[index] : nil
    }

    var positionText: String {
        photos.isEmpty ? "" : "\(index + 1) / \(photos.count)"
    }

    /// "소화 중" 띠의 "N장 중 M장". 다 소화했으면 nil.
    var progressText: String? {
        let total = photos.count
        let done = photos.filter { [.ready, .lowOcr, .failed].contains($0.status) }.count
        guard total > 0, done < total else { return nil }
        return "\(total)장 중 \(done)장"
    }

    private var hasDigesting: Bool {
        photos.contains { $0.status == .queued || $0.status == .processing }
    }

    var canComplete: Bool {
        loadState == .loaded && pendingUploads == 0 && !hasDigesting
    }

    var completeHint: String? {
        if pendingUploads > 0 { return "다 올라가면 마칠 수 있어요. 닫아도 이어서 하기에 남아요" }
        if hasDigesting { return "소화가 끝나면 마칠 수 있어요" }
        return nil
    }

    func selection(photoId: String) -> PhotoSelection? {
        selections[photoId]
    }

    var nextButtonText: String {
        let count = current.flatMap { selections[$0.photoId] }?.keepCount ?? 0
        let isLast = index >= photos.count - 1
        return isLast ? "\(count)개 남기고 마치기" : "\(count)개 남기고 다음 사진"
    }

    var showsKeySentences: Bool {
        guard let current, current.status == .ready else { return false }
        return current.marked.isEmpty
    }

    func pageText(photoId: String) -> String {
        guard let page = photos.first(where: { $0.photoId == photoId })?.pageNumber else { return "쪽수 넣기" }
        return "\(page)쪽"
    }

    // MARK: 불러오기

    func onAppear() async {
        isVisible = true
        await refreshUploads()
        await fetch(conditional: false)
    }

    func retry() async {
        guard !isFetching else { return }
        loadState = .loading
        await fetch(conditional: false)
    }

    func pollIfDue() async {
        guard isVisible, isForeground else { return }
        // 올라가는 사진 수는 큐만 보면 되어 틱마다 센다(다 올라가면 마치기가 켜지게, REV-15).
        await refreshUploads()
        guard loadState == .loaded, let pollAfterMs, let lastFetchedAt else { return }
        guard now().timeIntervalSince(lastFetchedAt) * 1000 >= Double(pollAfterMs) else { return }
        await fetch(conditional: true)
    }

    func onDisappear() {
        isVisible = false
    }

    /// 다시 보일 때(다시 찍기 화면을 닫고 돌아옴).
    func viewDidAppear() {
        isVisible = true
    }

    func sceneDidEnterBackground() {
        isForeground = false
    }

    func sceneBecameActive() async {
        isForeground = true
        await refreshUploads()
        guard isVisible, loadState == .loaded else { return }
        await fetch(conditional: true)
    }

    func refreshUploads() async {
        pendingUploads = await uploadQueue?.pendingCount(sessionId: sessionId) ?? 0
        uploadBannerText = pendingUploads > 0 ? "\(pendingUploads)장 올리는 중" : nil
    }

    private func fetch(conditional: Bool) async {
        guard !isFetching else { return }
        isFetching = true
        defer { isFetching = false }
        do {
            switch try await reviewAPI.review(sessionId: sessionId, ifNoneMatch: conditional ? etag : nil) {
            case .notModified:
                lastFetchedAt = now()
            case .fresh(let review, let etag):
                self.etag = etag
                apply(review)
                lastFetchedAt = now()
                loadState = .loaded
            }
        } catch APIError.network {
            // 이미 보이는 화면이 있으면 그대로 둔다(다시 부르기 실패). 다음 시도도 같은 간격 뒤에.
            lastFetchedAt = now()
            if loadState != .loaded { loadState = .offline }
        } catch {
            lastFetchedAt = now()
            if loadState != .loaded { loadState = .failed }
        }
    }

    private func apply(_ review: SessionReview) {
        let currentId = current?.photoId
        photos = review.photos.filter { $0.status != .registered }.sorted { $0.shotOrder < $1.shotOrder }
        progress = review.progress
        pollAfterMs = review.pollAfterMs
        // 처음 받은 사진만 처음 선택을 만든다. 이미 고르던 것은 그대로.
        for photo in photos where selections[photo.photoId] == nil && Self.isSelectable(photo) {
            selections[photo.photoId] = PhotoSelection(photo: photo)
        }
        if let currentId, let found = photos.firstIndex(where: { $0.photoId == currentId }) {
            index = found
        } else {
            index = min(index, max(photos.count - 1, 0))
        }
    }

    private static func isSelectable(_ photo: ReviewPhoto) -> Bool {
        [.ready, .lowOcr, .failed].contains(photo.status)
    }

    // MARK: 넘기기(저장은 단위 11)

    func showNext() {
        if index < photos.count - 1 { index += 1 }
    }

    func showPrevious() {
        if index > 0 { index -= 1 }
    }

    // MARK: 사진 카드

    /// 빈 글(→ null) 또는 1~9999 정수. 쪽수 범위는 서버 검증과 같은 계약 값이다.
    static func isValidPageNumber(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        guard trimmed.allSatisfy(\.isASCII), let value = Int(trimmed) else { return false }
        return (1...9999).contains(value)
    }

    func changePageNumber(photoId: String, text: String) async {
        guard Self.isValidPageNumber(text) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let page = trimmed.isEmpty ? nil : Int(trimmed)
        do {
            let saved = try await photosAPI.changePageNumber(photoId: photoId, page: page)
            if let found = photos.firstIndex(where: { $0.photoId == photoId }) {
                photos[found].pageNumber = saved
            }
            message = nil
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
    }

    func originalImage(photoId: String) async -> Data? {
        if let url = await uploadQueue?.localImage(photoId: photoId), let data = try? Data(contentsOf: url) {
            return data
        }
        return try? await imageLoader.image(photoId: photoId)
    }

    /// 기기에 있는 그 사진(썸네일용).
    func localImageURL(photoId: String) async -> URL? {
        await uploadQueue?.localImage(photoId: photoId)
    }

    func close() {
        onClose()
    }
}

extension ReviewModel: CustomStringConvertible {
    nonisolated var description: String { "ReviewModel" }
}
