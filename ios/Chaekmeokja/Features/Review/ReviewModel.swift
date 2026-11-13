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

    /// 줄 체크: 범위 전체가 들어가거나 빠진다.
    mutating func toggle(_ range: ReviewRange) {
        if let found = ranges.firstIndex(of: range) {
            ranges.remove(at: found)
        } else if !ranges.contains(where: { $0.start <= range.end && range.start <= $0.end }) {
            ranges.append(range)
            normalize()
        }
    }

    /// 나누기. `after`는 왼쪽 조각의 마지막 idx들. 나뉜 범위는 모두 선택된 채.
    mutating func split(_ range: ReviewRange, after points: [Int]) -> Bool {
        let cuts = Set(points.filter { $0 >= range.start && $0 < range.end }).sorted()
        guard !cuts.isEmpty, let found = ranges.firstIndex(of: range) else { return false }
        ranges.remove(at: found)
        var start = range.start
        for cut in cuts {
            ranges.append(ReviewRange(start: start, end: cut))
            start = cut + 1
        }
        ranges.append(ReviewRange(start: start, end: range.end))
        normalize()
        return true
    }

    /// 다시 합치기: 원래 범위와 겹치는 조각을 모두 빼고 원래 범위 하나로(겹치는 범위가 남지 않게).
    mutating func merge(_ original: ReviewRange) {
        ranges.removeAll { $0.start <= original.end && original.start <= $0.end }
        ranges.append(original)
        normalize()
    }

    /// 다시 잇기: 바로 붙은 두 선택 범위를 하나로.
    mutating func join(_ left: ReviewRange, _ right: ReviewRange) {
        guard left.end + 1 == right.start, ranges.contains(left), ranges.contains(right) else { return }
        ranges.removeAll { $0 == left || $0 == right }
        ranges.append(ReviewRange(start: left.start, end: right.end))
        normalize()
    }

    /// 다른 문장 누르기(REV-14). 든 범위가 있으면 그 범위를 빼고, 없으면 한 문장 범위를 넣고 바로 옆 범위와 합친다.
    mutating func tap(_ idx: Int) {
        if let found = ranges.firstIndex(where: { $0.start <= idx && idx <= $0.end }) {
            ranges.remove(at: found)
            return
        }
        var merged = ReviewRange(start: idx, end: idx)
        if let left = ranges.firstIndex(where: { $0.end == idx - 1 }) {
            merged.start = ranges[left].start
            ranges.remove(at: left)
        }
        if let right = ranges.firstIndex(where: { $0.start == idx + 1 }) {
            merged.end = ranges[right].end
            ranges.remove(at: right)
        }
        ranges.append(merged)
        normalize()
    }

    private mutating func normalize() {
        ranges.sort { $0.start < $1.start }
    }
}

/// 되짚어 보기 화면의 문장 줄 하나.
struct ReviewRow: Identifiable, Equatable {
    enum Kind: Equatable {
        case marked
        case recommended
        case other
    }

    var range: ReviewRange
    var text: String
    var isSelected: Bool
    var kind: Kind
    var id: String { "\(range.start)-\(range.end)" }
}

/// 펼친 "이 페이지의 문장" 한 줄. 고른 이웃 문장은 한 줄로 묶인다.
struct ReviewPageRow: Identifiable, Equatable {
    var range: ReviewRange
    var sentences: [ReviewSentence]
    var isSelected: Bool
    var tag: String?
    var id: Int { range.start }
}

/// 이웃 문장과 묶였다는 알림. `idx`는 방금 고른 문장.
struct MergeNotice: Equatable {
    var photoId: String
    var idx: Int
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
    /// 원본 보기에서 쪽수 저장이 실패했을 때 그 시트 안에 보이는 문구. 뒤 화면의 `message`와 따로 둔다.
    private(set) var pageSaveError: String?
    /// 쪽수 저장 요청이 도는 사진. 시트를 닫았다 열어도 같은 사진에 두 번 보내지 않는다(위험: 중복).
    private var savingPagePhotoIds: Set<String> = []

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
    private let sentencesAPI: any ReviewSentencesAPI
    private let config: @MainActor () -> AppConfig?
    /// 이 사진에서 나눈 원래 범위(사진 ID별). 사진을 떠나면 비운다(REV-05).
    private var splitRecords: [String: [ReviewRange]] = [:]
    private var sentencesByPhoto: [String: [ReviewSentence]] = [:]
    /// 이 사진에서 나누기·다른 문장으로 생긴 범위. 체크를 풀어도 줄로 남게(사진을 떠나면 비움).
    private var pieces: [String: [ReviewRange]] = [:]
    private(set) var isShowingOtherSentences = false
    /// "옆 문장과 묶었어요" 띠. 3초 뒤 화면이 지운다.
    private(set) var mergeNotice: MergeNotice?
    private var notifiedMergePhotos: Set<String> = []
    private let saveAPI: any ReviewSaveAPI
    private let onRoute: @MainActor (SessionRoute) -> Void
    /// 처음 받은 고르기. 바뀐 것이 있을 때만 저장한다.
    private var savedSelections: [String: PhotoSelection] = [:]
    private(set) var isSaving = false
    private(set) var isCompleting = false
    private(set) var showsCloseWithoutSaving = false
    /// 떠 있는 다시 찍기(S06). 닫히면 nil.
    private(set) var capture: CaptureModel?
    /// 바꿀 사진이 아직 등록 전인 자리(바뀌는 photoId → 기기 사진 파일).
    private var replacements: [String: URL] = [:]
    /// 올라간 뒤 목록을 한 번 다시 받은 바꿀 사진(큐 key).
    private var refetchedReplacementKeys: Set<String> = []
    /// 늦게 끝난 낡은 refreshUploads가 덮어쓰지 않게.
    private var refreshGeneration = 0
    private let camera: any CameraAccess
    private let processor: any PhotoProcessing
    private let photoLibrary: any PhotoLibrarySaving
    private let openURL: @MainActor (URL) -> Void
    private let triggerUploads: @MainActor () -> Void

    init(
        sessionId: String,
        reviewAPI: any ReviewAPI,
        photosAPI: any PhotosAPI,
        imageLoader: PhotoImageLoader,
        uploadQueue: UploadQueue?,
        now: @escaping @MainActor () -> Date = { Date() },
        onClose: @escaping @MainActor () -> Void,
        sentencesAPI: any ReviewSentencesAPI = NoReviewSentencesAPI(),
        config: @escaping @MainActor () -> AppConfig? = { nil },
        saveAPI: any ReviewSaveAPI = NoReviewSaveAPI(),
        onRoute: @escaping @MainActor (SessionRoute) -> Void = { _ in },
        camera: any CameraAccess = SystemCameraAccess(),
        processor: any PhotoProcessing = PhotoProcessor(detector: VisionDocumentDetector()),
        photoLibrary: any PhotoLibrarySaving = NoPhotoLibrary(),
        openURL: @escaping @MainActor (URL) -> Void = { _ in },
        triggerUploads: @escaping @MainActor () -> Void = {}
    ) {
        self.sessionId = sessionId
        self.reviewAPI = reviewAPI
        self.photosAPI = photosAPI
        self.imageLoader = imageLoader
        self.uploadQueue = uploadQueue
        self.now = now
        self.onClose = onClose
        self.sentencesAPI = sentencesAPI
        self.config = config
        self.saveAPI = saveAPI
        self.onRoute = onRoute
        self.camera = camera
        self.processor = processor
        self.photoLibrary = photoLibrary
        self.openURL = openURL
        self.triggerUploads = triggerUploads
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

    /// "소화 중" 띠에 넘길 소화한 장 수. 다 소화했으면 nil.
    var digestProgress: ReviewDigestProgress? {
        let total = photos.count
        let done = photos.filter { [.ready, .lowOcr, .failed].contains($0.status) }.count
        guard total > 0, done < total else { return nil }
        return ReviewDigestProgress(done: done, total: total)
    }

    /// "소화 중" 띠의 "N장 중 M장". 다 소화했으면 nil.
    var progressText: String? {
        digestProgress.map { "\($0.total)장 중 \($0.done)장" }
    }

    private var hasDigesting: Bool {
        photos.contains { $0.status == .queued || $0.status == .processing }
    }

    var canComplete: Bool {
        loadState == .loaded && pendingUploads == 0 && !hasDigesting && !isCompleting && !isSaving
    }

    /// 넘겨 볼 사진이 한 장도 없을 때 본문에 보일 안내(QA4-03). 서버에 등록만 되고 이 기기 큐에 없는 사진은
    /// 다른 기기(또는 지우기 전 설치)에서 찍은 것이라 여기서 올릴 수 없다.
    var emptyState: ReviewEmptyState? {
        guard loadState == .loaded, photos.isEmpty else { return nil }
        return pendingUploads > 0 ? .uploading : .notUploaded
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
        // 넘겨 볼 사진이 없으면 남길 문장도 없다(QA4-03).
        if photos.isEmpty { return "마치기" }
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
        refreshGeneration += 1
        let generation = refreshGeneration
        let pending = await uploadQueue?.pendingCount(sessionId: sessionId) ?? 0
        // 옛 사진이 목록에 남아 있는 동안은 큐 단계와 상관없이 그 자리를 "올리는 중"으로 둔다.
        let listed = Set(photos.map(\.photoId))
        var found: [String: URL] = [:]
        var refetch = false
        if let uploadQueue {
            for meta in await uploadQueue.items() where meta.sessionId == sessionId {
                guard let replaced = meta.replacesPhotoId, listed.contains(replaced) else { continue }
                found[replaced] = await uploadQueue.photoDirectory(key: meta.key)
                    .appending(path: UploadQueue.photoFile)
                if meta.state == .uploaded, !refetchedReplacementKeys.contains(meta.key) {
                    refetchedReplacementKeys.insert(meta.key)
                    refetch = true
                }
            }
        }
        guard generation == refreshGeneration else { return }
        pendingUploads = pending
        uploadBannerText = pending > 0 ? "\(pending)장 올리는 중" : nil
        replacements = found
        // 다 올라갔으면 pollAfterMs가 없어도 목록을 한 번 받아 새 사진으로 바꾼다.
        if refetch, loadState == .loaded { await fetch(conditional: false) }
    }

    // MARK: 다시 찍기(REV-08)

    /// low_ocr·failed 사진의 "다시 찍기". S06 다시 찍기 모드로 연다(한도를 보지 않음).
    func retake() {
        guard capture == nil, !isSaving, !isCompleting, let photo = current,
            photo.status == .lowOcr || photo.status == .failed,
            !isReplacing(photoId: photo.photoId)
        else { return }
        capture = CaptureModel(
            sessionId: sessionId,
            mode: .retake(replacesPhotoId: photo.photoId, shotOrder: photo.shotOrder),
            camera: camera,
            processor: processor,
            photoLibrary: photoLibrary,
            uploadQueue: uploadQueue,
            config: config,
            photoCount: { 0 },
            now: now,
            openURL: openURL,
            triggerUploads: triggerUploads,
            onConfirmed: { [weak self] in await self?.refreshUploads() },
            onClose: { [weak self] in self?.capture = nil },
            onEndReading: {}
        )
    }

    func isReplacing(photoId: String) -> Bool {
        replacements[photoId] != nil
    }

    func replacementImageURL(photoId: String) -> URL? {
        replacements[photoId]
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
        // 서버 목록에서 옛 사진이 빠졌으면 그 자리는 이제 서버 상태를 따른다.
        let listed = Set(photos.map(\.photoId))
        replacements = replacements.filter { listed.contains($0.key) }
        // 처음 받은 사진만 처음 선택을 만든다. 이미 고르던 것은 그대로.
        for photo in photos where selections[photo.photoId] == nil && Self.isSelectable(photo) {
            let selection = PhotoSelection(photo: photo)
            selections[photo.photoId] = selection
            savedSelections[photo.photoId] = selection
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
        guard index < photos.count - 1 else { return }
        leaveCurrent()
        index += 1
    }

    func showPrevious() {
        guard index > 0 else { return }
        leaveCurrent()
        index -= 1
    }

    /// 사진을 떠날 때. 나눈 기록은 버리고 범위만 남긴다(REV-05).
    private func leaveCurrent() {
        if let photoId = current?.photoId {
            splitRecords[photoId] = nil
            pieces[photoId] = nil
        }
        isShowingOtherSentences = false
        mergeNotice = nil
    }

    // MARK: 고르기(REV-02~06·10·14)

    private func changeCurrent(_ change: (inout PhotoSelection) -> Void) {
        guard let photoId = current?.photoId, var selection = selections[photoId] else { return }
        // 바꾸기 전 범위도 조각으로 남긴다. 다시 들어와 끈 줄이 목록에서 사라지지 않게(QA7-02).
        let before = selection.ranges
        change(&selection)
        // 건너뛴 사진에서 다시 고르면 건너뛰기를 푼다.
        selection.skipped = false
        selections[photoId] = selection
        for range in selection.ranges + before where !(pieces[photoId] ?? []).contains(range) {
            pieces[photoId, default: []].append(range)
        }
    }

    func toggle(_ range: ReviewRange) {
        changeCurrent { $0.toggle(range) }
    }

    func split(_ range: ReviewRange, after points: [Int]) {
        guard let photoId = current?.photoId else { return }
        var didSplit = false
        changeCurrent { didSplit = $0.split(range, after: points) }
        if didSplit, !(splitRecords[photoId] ?? []).contains(range) {
            splitRecords[photoId, default: []].append(range)
        }
    }

    func splitOriginals(photoId: String) -> [ReviewRange] {
        splitRecords[photoId] ?? []
    }

    func merge(_ original: ReviewRange) {
        guard let photoId = current?.photoId, (splitRecords[photoId] ?? []).contains(original) else { return }
        changeCurrent { $0.merge(original) }
        // 합친 범위와 겹치는 다른 나눈 기록도 버린다(합친 뒤 또 합쳐 겹치지 않게).
        splitRecords[photoId]?.removeAll { $0.start <= original.end && original.start <= $0.end }
    }

    var otherSentences: [ReviewSentence] {
        current.flatMap { sentencesByPhoto[$0.photoId] } ?? []
    }

    func showOtherSentences() async {
        guard let photoId = current?.photoId else { return }
        if sentencesByPhoto[photoId] == nil {
            do {
                sentencesByPhoto[photoId] = try await sentencesAPI.sentences(photoId: photoId)
                message = nil
            } catch APIError.network {
                message = "인터넷에 연결되어 있지 않아요"
                return
            } catch {
                message = "잠시 뒤에 다시 해 주세요"
                return
            }
        }
        guard current?.photoId == photoId else { return }
        isShowingOtherSentences = true
    }

    func hideOtherSentences() {
        isShowingOtherSentences = false
    }

    func tapSentence(idx: Int) {
        guard let photoId = current?.photoId else { return }
        let wasSelected = selections[photoId]?.ranges.contains { $0.start <= idx && idx <= $0.end } ?? false
        changeCurrent { $0.tap(idx) }
        // 고른 문장이 이웃과 묶였으면 사진마다 처음 한 번 알린다.
        guard !wasSelected, !notifiedMergePhotos.contains(photoId),
            let merged = selections[photoId]?.ranges.first(where: { $0.start <= idx && idx <= $0.end }),
            merged.end > merged.start
        else { return }
        notifiedMergePhotos.insert(photoId)
        mergeNotice = MergeNotice(photoId: photoId, idx: idx)
    }

    /// 띠의 "따로 두기": 방금 고른 문장만 따로 떼어 선택한 채로 둔다.
    func keepApart() {
        guard let notice = mergeNotice, current?.photoId == notice.photoId,
            let range = selections[notice.photoId]?.ranges.first(where: {
                $0.start <= notice.idx && notice.idx <= $0.end
            })
        else {
            mergeNotice = nil
            return
        }
        var points: [Int] = []
        if notice.idx > range.start { points.append(notice.idx - 1) }
        if notice.idx < range.end { points.append(notice.idx) }
        split(range, after: points)
        mergeNotice = nil
    }

    func dismissMergeNotice() {
        mergeNotice = nil
    }

    /// 묶음 가위: 이 문장 뒤에서 나눈다.
    func cut(_ range: ReviewRange, after idx: Int) {
        split(range, after: [idx])
    }

    /// 나눈 틈의 "다시 잇기".
    func join(_ left: ReviewRange, _ right: ReviewRange) {
        changeCurrent { $0.join(left, right) }
    }

    /// 펼친 목록 줄: 문장 순서대로, 고른 범위는 한 줄로 묶는다(QA6-01).
    var pageRows: [ReviewPageRow] {
        guard let photo = current else { return [] }
        let ranges = selections[photo.photoId]?.ranges ?? []
        var rows: [ReviewPageRow] = []
        for sentence in otherSentences {
            if let range = ranges.first(where: { $0.start <= sentence.idx && sentence.idx <= $0.end }) {
                guard sentence.idx == range.start || rows.last?.range != range else { continue }
                rows.append(
                    ReviewPageRow(
                        range: range, sentences: sentences(in: range), isSelected: true,
                        tag: Self.tag(for: sentences(in: range))))
            } else {
                rows.append(
                    ReviewPageRow(
                        range: ReviewRange(start: sentence.idx, end: sentence.idx), sentences: [sentence],
                        isSelected: false, tag: Self.tag(for: [sentence])))
            }
        }
        return rows
    }

    /// 묶음 안에 표시한 문장이 하나라도 있으면 그 태그를 둔다. 앞 문장이 붙어도 잃지 않게(QA7-03).
    private static func tag(for sentences: [ReviewSentence]) -> String? {
        if sentences.contains(where: \.marked) { return "표시한 문장" }
        if sentences.contains(where: \.recommended) { return "추천" }
        return nil
    }

    /// 지금 사진 문장(나누기 자리 고르기, 나뉜 줄 글). 받은 적 없으면 받는다.
    @discardableResult
    func loadSentences() async -> Bool {
        guard let photoId = current?.photoId else { return false }
        if sentencesByPhoto[photoId] != nil { return true }
        do {
            sentencesByPhoto[photoId] = try await sentencesAPI.sentences(photoId: photoId)
            return true
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
        return false
    }

    func sentences(in range: ReviewRange) -> [ReviewSentence] {
        otherSentences.filter { $0.idx >= range.start && $0.idx <= range.end }
    }

    /// 화면 줄: 선택 범위와, 그와 겹치지 않는 표시·추천 묶음. `start` 순.
    var rows: [ReviewRow] {
        guard let photo = current, let selection = selections[photo.photoId] else { return [] }
        let known: [(ReviewRange, String, ReviewRow.Kind)] =
            photo.marked.map { (ReviewRange(start: $0.start, end: $0.end), $0.text, .marked) }
            + photo.recommended.map { (ReviewRange(start: $0.start, end: $0.end), $0.text, .recommended) }
        func text(for range: ReviewRange) -> String {
            if let match = known.first(where: { $0.0 == range }) { return match.1 }
            let parts = sentences(in: range).map(\.text)
            return parts.isEmpty ? "" : parts.joined(separator: " ")
        }
        func kind(for range: ReviewRange) -> ReviewRow.Kind {
            known.first { $0.0.start <= range.end && range.start <= $0.0.end }?.2 ?? .other
        }
        var rows = selection.ranges.map {
            ReviewRow(range: $0, text: text(for: $0), isSelected: true, kind: kind(for: $0))
        }
        func overlapsShown(_ range: ReviewRange) -> Bool {
            rows.contains { $0.range.start <= range.end && range.start <= $0.range.end }
        }
        // 이 사진에서 생긴 조각이 먼저, 그다음 표시·추천 묶음. 이미 보이는 줄과 겹치면 뺀다.
        for range in pieces[photo.photoId] ?? [] where !overlapsShown(range) {
            rows.append(ReviewRow(range: range, text: text(for: range), isSelected: false, kind: kind(for: range)))
        }
        for (range, knownText, kind) in known {
            if !overlapsShown(range) {
                rows.append(ReviewRow(range: range, text: knownText, isSelected: false, kind: kind))
                continue
            }
            // 일부만 고른 묶음: 남은 문장을 이어진 덩어리로 보인다. 나눈 뒤 나갔다 와도 사라지지 않게(QA7-02).
            var rest: [ReviewRange] = []
            for idx in range.start...range.end where !overlapsShown(ReviewRange(start: idx, end: idx)) {
                if let last = rest.last, last.end + 1 == idx {
                    rest[rest.count - 1].end = idx
                } else {
                    rest.append(ReviewRange(start: idx, end: idx))
                }
            }
            for part in rest {
                rows.append(ReviewRow(range: part, text: text(for: part), isSelected: false, kind: kind))
            }
        }
        return rows.sorted { $0.range.start < $1.range.start }
    }

    /// 글이 비어 보일 줄이 있다: 저장된 고르기에 표시, 추천과 범위가 다른 줄(다른 문장, 나눈 조각)이 있는데
    /// 이 사진 문장을 아직 받지 않았다. 다시 들어오면 화면 모델이 새로 만들어져 문장을 다시 받아야 한다.
    var needsSentenceTexts: Bool {
        rows.contains { $0.text.isEmpty }
    }

    func canSaveManualText(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let limit = config()?.manualTextMaxLength else { return false }
        return trimmed.count <= limit
    }

    var canAddManualText: Bool {
        guard let photoId = current?.photoId, let selection = selections[photoId],
            let limit = config()?.reviewManualTextsMax
        else { return false }
        return selection.manualTexts.count < limit
    }

    func addManualText(_ text: String) {
        guard canSaveManualText(text), canAddManualText else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        changeCurrent { $0.manualTexts.append(trimmed) }
    }

    /// 직접 쓴 문장을 고친다(QA7-05). 개수는 그대로라 개수 한도는 보지 않는다.
    func updateManualText(at index: Int, _ text: String) {
        guard canSaveManualText(text) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        changeCurrent { selection in
            guard selection.manualTexts.indices.contains(index) else { return }
            selection.manualTexts[index] = trimmed
        }
    }

    func removeManualText(at index: Int) {
        changeCurrent { selection in
            guard selection.manualTexts.indices.contains(index) else { return }
            selection.manualTexts.remove(at: index)
        }
    }

    // MARK: 사진 카드

    /// 빈 글(→ null) 또는 1~9999 정수. 쪽수 범위는 서버 검증과 같은 계약 값이다.
    static func isValidPageNumber(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return true }
        guard trimmed.allSatisfy(\.isASCII), let value = Int(trimmed) else { return false }
        return (1...9999).contains(value)
    }

    /// 원본 보기 "저장". 실패 문구는 `pageSaveError`에 둔다.
    func changePageNumber(photoId: String, text: String) async {
        guard Self.isValidPageNumber(text), !savingPagePhotoIds.contains(photoId) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let page = trimmed.isEmpty ? nil : Int(trimmed)
        pageSaveError = nil
        savingPagePhotoIds.insert(photoId)
        defer { savingPagePhotoIds.remove(photoId) }
        do {
            let saved = try await photosAPI.changePageNumber(photoId: photoId, page: page)
            if let found = photos.firstIndex(where: { $0.photoId == photoId }) {
                photos[found].pageNumber = saved
            }
        } catch APIError.network {
            pageSaveError = "인터넷에 연결되어 있지 않아요"
        } catch {
            pageSaveError = "잠시 뒤에 다시 해 주세요"
        }
    }

    /// 원본 보기를 열 때. 앞서 닫은 시트의 실패 문구를 지운다.
    func clearPageSaveError() {
        pageSaveError = nil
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

    // MARK: 저장과 마치기(REV-12·13)

    private enum SaveResult {
        case saved
        /// 409·422 뒤 다시 불러옴. 머문다.
        case reloaded
        /// 연결 실패·5xx. 머물고 문구.
        case failed
        case sessionClosed
    }

    /// 지금 사진을 떠나기 전 저장. 바뀐 것이 없으면 부르지 않는다.
    private func saveCurrent(overriding override: PhotoSelection? = nil) async -> SaveResult {
        guard let photo = current, Self.isSelectable(photo), var selection = selections[photo.photoId] else {
            return .saved
        }
        if let override { selection = override }
        guard selection != savedSelections[photo.photoId] else { return .saved }
        isSaving = true
        defer { isSaving = false }
        let draft = ReviewDraftRequest(
            selections: selection.ranges, manualTexts: selection.manualTexts, skipped: selection.skipped)
        do {
            try await saveAPI.saveDraft(sessionId: sessionId, photoId: photo.photoId, draft: draft)
            // 보내는 동안 바꾼 고르기는 덮어쓰지 않는다. 건너뛰기만 보낸 값을 그대로 둔다.
            if override != nil { selections[photo.photoId] = selection }
            savedSelections[photo.photoId] = selection
            message = nil
            return .saved
        } catch APIError.server(409, "SESSION_CLOSED", _) {
            onClose()
            return .sessionClosed
        } catch APIError.server(409, "REVIEW_NOT_READY", _), APIError.server(409, "INVALID_STATE", _),
            APIError.server(422, _, _)
        {
            await fetch(conditional: false)
            return .reloaded
        } catch {
            message = "저장하지 못했어요. 다시 해 주세요"
            return .failed
        }
    }

    func next() async {
        guard !isSaving, !isCompleting else { return }
        if index >= photos.count - 1 {
            await complete()
            return
        }
        guard await saveCurrent() == .saved else { return }
        showNext()
    }

    func previous() async {
        guard !isSaving, !isCompleting, index > 0 else { return }
        guard await saveCurrent() == .saved else { return }
        showPrevious()
    }

    func skip() async {
        guard !isSaving, !isCompleting, let photo = current, photo.status == .lowOcr || photo.status == .failed,
            var selection = selections[photo.photoId]
        else { return }
        selection.skipped = true
        selection.ranges = []
        selection.manualTexts = []
        guard await saveCurrent(overriding: selection) == .saved else { return }
        showNext()
    }

    func closeReview() async {
        guard !isSaving, !isCompleting else { return }
        switch await saveCurrent() {
        case .saved:
            showsCloseWithoutSaving = false
            onClose()
        case .failed:
            showsCloseWithoutSaving = true
        case .reloaded:
            showsCloseWithoutSaving = false
        case .sessionClosed:
            break
        }
    }

    func closeWithoutSaving() {
        showsCloseWithoutSaving = false
        onClose()
    }

    func complete() async {
        guard canComplete else { return }
        isCompleting = true
        defer { isCompleting = false }
        let saved = await saveCurrentWhileCompleting()
        guard saved else { return }
        let key = await uploadQueue?.completeKey(sessionId: sessionId) ?? UUID().uuidString.lowercased()
        do {
            let next = try await saveAPI.completeReview(sessionId: sessionId, idempotencyKey: key)
            await uploadQueue?.clearCompleteKey(sessionId: sessionId)
            message = nil
            onRoute(next == .action ? .action(sessionId: sessionId) : .summary(sessionId: sessionId))
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch APIError.server(409, "IDEMPOTENCY_IN_PROGRESS", _) {
            message = "잠시 뒤에 다시 해 주세요"
        } catch APIError.server(409, "REVIEW_NOT_READY", _), APIError.server(409, "INVALID_STATE", _) {
            await fetch(conditional: false)
        } catch APIError.server(409, "SESSION_CLOSED", _) {
            // 다른 기기에서 마쳤다. 이 세션 키는 더 쓰지 않는다.
            await uploadQueue?.clearCompleteKey(sessionId: sessionId)
            onClose()
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
    }

    /// 마치기 안의 저장. `isCompleting` 동안이라 `isSaving` 막기를 따로 둔다.
    private func saveCurrentWhileCompleting() async -> Bool {
        await saveCurrent() == .saved
    }
}

extension ReviewModel: CustomStringConvertible {
    nonisolated var description: String { "ReviewModel" }
}

/// 되짚어 보기에 넘겨 볼 사진이 없을 때의 안내.
enum ReviewEmptyState: Equatable {
    /// 이 기기 큐에서 아직 올리는 중.
    case uploading
    /// 서버에 등록만 되고 이 기기에는 없음.
    case notUploaded

    var title: String {
        switch self {
        case .uploading: "사진을 올리고 있어요"
        case .notUploaded: "사진이 아직 올라오지 않았어요"
        }
    }

    var detail: String {
        switch self {
        case .uploading: "다 올라가면 여기서 문장을 고를 수 있어요"
        case .notUploaded: "사진을 찍은 기기에서 앱을 열면 사진이 올라가요. 그다음 여기서 문장을 고를 수 있어요"
        }
    }
}

/// 되짚어 보기 "소화 중" 띠의 소화한 장 수와 전체 장 수.
struct ReviewDigestProgress: Equatable {
    let done: Int
    let total: Int
}
