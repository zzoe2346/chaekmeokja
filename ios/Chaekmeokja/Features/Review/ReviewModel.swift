import APIClient
import DesignSystem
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

/// 사진 한 장의 고르기. 서버 확정 규칙과 같은 모양.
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

    /// 묶기: 바로 붙은 두 선택 범위를 하나로.
    mutating func join(_ left: ReviewRange, _ right: ReviewRange) {
        guard left.end + 1 == right.start, ranges.contains(left), ranges.contains(right) else { return }
        ranges.removeAll { $0 == left || $0 == right }
        ranges.append(ReviewRange(start: left.start, end: right.end))
        normalize()
    }

    /// 다른 문장 누르기(REV-14). 든 범위가 있으면 그 범위를 빼고, 없으면 한 문장 범위만 넣는다.
    /// 이웃과 합치지 않는다. 이으려면 두 줄 사이 버튼으로 `join`.
    mutating func tap(_ idx: Int) {
        if let found = ranges.firstIndex(where: { $0.start <= idx && idx <= $0.end }) {
            ranges.remove(at: found)
            return
        }
        ranges.append(ReviewRange(start: idx, end: idx))
        normalize()
    }

    private mutating func normalize() {
        ranges.sort { $0.start < $1.start }
    }
}

/// 지금 사진의 AI 추천 자리(문장 목록 위). 추천은 사용자가 누를 때만 고른다.
enum ReviewRecommendSlot: Equatable {
    /// 아무것도 두지 않음(받을 수 없는 사진이거나, 추천 카드가 이미 보임).
    case hidden
    /// "AI 추천 받기" 버튼.
    case button
    /// "AI 추천을 고르는 중" 줄.
    case pending
    /// 다 골랐는데 추천할 문장이 없음. 작은 글자 한 줄.
    case notFound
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

/// 되짚어 보기(S08) 화면 모델.
@MainActor
@Observable
final class ReviewModel {
    private(set) var loadState: ReviewLoadState = .loading
    /// 화면이 그리는 불러오기 상태. 서랍에서 책을 정해 열어 바로 마치는 동안은 불러오는 중으로 두어,
    /// 고르기 화면을 잠깐 보였다가 결산으로 넘어가지 않게 한다(움직임 한 번).
    var shownLoadState: ReviewLoadState {
        waitsForChosenComplete ? .loading : loadState
    }
    /// 넘겨 볼 사진: 서버 사진 중 `registered`를 뺀 것, `shotOrder` 순.
    private(set) var photos: [ReviewPhoto] = []
    private(set) var index = 0
    /// 마지막 넘김이 다음 쪽이었는지. 사진 카드가 그 쪽에서 들어온다.
    private(set) var movedForward = true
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
    /// 마지막으로 목록을 받을 때 이 기기에서 올라가던 사진 수. 그 뒤 하나라도 다 올라가면 목록을 다시 받는다.
    /// 올라가던 사진은 서버가 `registered`로 주고 `pollAfterMs`도 주지 않아, 다시 받지 않으면 "아직 올라오지 않았어요"에 머문다.
    private var uploadsAtFetch = 0
    /// 띠 끝의 올리는 중 칸 수. 다시 찍어 올리는 사진은 제자리 칸이 올리는 중이라 빼고 센다.
    private var tailUploads = 0
    /// 다 읽음·못 읽음 상태일 때 화면에 띄운 사진. 열 때와 "다음 사진"이 아직 안 본 사진을 먼저 고른다.
    private var seenPhotoIds: Set<String> = []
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
    /// 체크한 문장마다 고른 울림(1~5). 키는 `levelKey`. 마치기 응답의 문장 ID에 저장한다.
    private(set) var levelRatings: [String: Int] = [:]
    /// 마치기 뒤 문장 하나의 울림 저장(`PUT /highlights/{id}/feeling`). 실패는 다음 단계를 막지 않는다.
    private let saveFeeling: @MainActor (_ highlightId: String, _ rating: Int) async throws -> Void
    /// 뒤에서 한 일의 실패 캡슐(`.dsNotice(_:tone: .failure)`). 다음 단계로 넘어간 뒤에도 앱 루트가 띄운다.
    private let showFailureNotice: @MainActor (_ text: String) -> Void
    /// 막 도착해 아직 드러내지 않은 추천(사진 ID → 범위, 드러낼 순서). 화면이 `revealArrivedRecommendations()`로
    /// 하나씩 드러낸다. 사진을 떠나면 비운다(남은 추천은 바로 보인다).
    private(set) var hiddenRecommendations: [String: [ReviewRange]] = [:]
    /// 도착한 추천 카드 사이 간격.
    private let revealStep: Duration
    private let recommendAPI: any ReviewRecommendAPI
    /// 이 화면에서 "AI 추천 받기"를 누른 사진. 늦게 온 옛 응답(`none`)이 버튼을 되살리지 않게 고르는 중으로 둔다.
    private var requestedRecommendPhotoIds: Set<String> = []
    /// 받기 요청이 도는 사진. 같은 사진에 두 번 보내지 않는다.
    private var requestingRecommendPhotoIds: Set<String> = []
    /// 받기 요청이 실패한 사진의 문구(버튼 곁). 다시 누르면 지운다.
    private(set) var recommendErrors: [String: String] = [:]
    /// 받기 요청 직후 다시 받기를 원했는데 다른 받기가 돌고 있었다. 그것이 끝나면 한 번 더 받는다.
    private var refetchAfterFetch = false
    /// 이 사진 하나만 본다(찍은 직후 고르기 시트). nil이면 세션의 모든 사진.
    private let focusPhotoId: String?
    /// 찍을 때 고른 문장(photoId → 범위). 처음 고르기를 만들 때 서버 draft가 없으면 이 값으로 미리 고른다.
    private var capturePicks: [String: [ReviewRange]] = [:]

    /// 스캔에서 연 문장 고르기. 문장 고르기를 미루지 않으므로 ✕는 고른 데까지 남기고 닫는다.
    enum ScanMode: Equatable {
        /// 책을 골라 찍었다. 마치면 결산.
        case book
        /// 서랍에 찍었다. 책 없이 고르고, 마치면 고른 문장을 지닌 채 서랍에 넣는다.
        case drawer
        /// 서랍에서 책을 정했다. 서랍에 넣을 때 고른 문장이 있으면 열자마자 마친다.
        case drawerBookChosen
    }

    /// nil이면 독서 세션의 되짚어 보기.
    let scanMode: ScanMode?
    /// 서랍 묶음의 문장 고르기를 마쳤다(고른 문장은 임시 저장에 있다).
    private let onKeptInDrawer: @MainActor (_ sessionId: String) -> Void
    /// 온보딩 예시 책(체험). 열 때마다 표시한 문장만 고른 처음 모습으로 시작하고, 마치면 고른 것과 상관없이
    /// 문장 3개(표시한 문장, AI 추천 문장, 그 밖의 첫 문장)를 남긴다. 사진 카드에는 쪽수 넣기 대신 시 제목을 보인다.
    private let isSample: Bool
    /// 홈 체험 카드로 연 연습 자리. 이미 끝난 예시 책 세션이라 서버에 저장도 마치기도 보내지 않고, 주 버튼은 "닫기"다.
    let isPractice: Bool
    /// 스캔에서 ✕를 눌렀을 때의 "고른 문장까지 남기고 닫을까요?".
    var showsScanCloseConfirm = false
    /// 서랍에서 책을 정한 뒤 바로 마치기를 이미 해 봤다. 실패하면 화면에 머물고 다시 하지 않는다.
    private var triedChosenComplete = false
    /// 서랍에서 책을 정해 열었고, 바로 마칠지 아직 모른다.
    private(set) var waitsForChosenComplete = false
    /// 마치기가 결산으로 보냈다.
    private var didRouteToSummary = false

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
        triggerUploads: @escaping @MainActor () -> Void = {},
        saveFeeling: @escaping @MainActor (_ highlightId: String, _ rating: Int) async throws -> Void = { _, _ in },
        showFailureNotice: @escaping @MainActor (_ text: String) -> Void = { text in
            DSNoticeCenter.shared.show(text, tone: .failure)
        },
        revealStep: Duration = .milliseconds(350),
        recommendAPI: any ReviewRecommendAPI = NoReviewRecommendAPI(),
        focusPhotoId: String? = nil,
        scanMode: ScanMode? = nil,
        onKeptInDrawer: @escaping @MainActor (_ sessionId: String) -> Void = { _ in },
        isSample: Bool = false,
        isPractice: Bool = false
    ) {
        self.scanMode = scanMode
        waitsForChosenComplete = scanMode == .drawerBookChosen
        self.onKeptInDrawer = onKeptInDrawer
        self.isSample = isSample
        self.isPractice = isPractice
        self.focusPhotoId = focusPhotoId
        self.recommendAPI = recommendAPI
        self.saveFeeling = saveFeeling
        self.showFailureNotice = showFailureNotice
        self.revealStep = revealStep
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

    /// 첫 불러오기 실패의 제목. 연결 실패도 다른 실패와 같은 제목이다.
    var loadMessage: String? {
        switch loadState {
        case .offline, .failed: String(localized: .reviewLoadFailed)
        case .loading, .loaded: nil
        }
    }

    /// 첫 불러오기 실패의 본문. 연결 실패면 연결 문구, 그 밖은 "잠시 뒤에 다시 해 주세요".
    var loadDetail: String? {
        switch loadState {
        case .offline: ErrorText.offline
        case .failed: ErrorText.retryLater
        case .loading, .loaded: nil
        }
    }

    var current: ReviewPhoto? {
        photos.indices.contains(index) ? photos[index] : nil
    }

    var positionText: String {
        photos.isEmpty ? "" : "\(index + 1) / \(photos.count)"
    }

    /// 맨 위 사진 띠. 사진마다 한 칸(넘겨 볼 순서), 그 뒤에 이 기기에서 올리는 중인 사진 수만큼 칸.
    var stripCells: [ReviewStripCell] {
        var cells = photos.enumerated().map { offset, photo in
            ReviewStripCell(
                id: photo.photoId, order: offset + 1, photoId: photo.photoId, status: stripStatus(photo),
                isCurrent: offset == index, pickedAtCapture: capturePicks[photo.photoId] != nil)
        }
        for number in 0..<tailUploads {
            cells.append(
                ReviewStripCell(
                    id: "upload-\(number + 1)", order: photos.count + number + 1, photoId: nil, status: .uploading,
                    isCurrent: false))
        }
        return cells
    }

    private func stripStatus(_ photo: ReviewPhoto) -> ReviewStripStatus {
        if isReplacing(photoId: photo.photoId) { return .uploading }
        switch photo.status {
        case .ready: return .done
        case .lowOcr, .failed: return .unreadable
        case .queued, .processing, .registered, .unknown: return .reading
        }
    }

    /// 못 읽은 지금 사진의 아래 막대가 "다시 찍기 · 직접 입력하기 · 건너뛰기"인지.
    /// 직접 쓴 문장이 생기거나 건너뛰면 평소 막대(이전 + 다음 사진)로 돌아간다.
    var showsUnreadableBar: Bool {
        guard let photo = current, photo.status == .lowOcr || photo.status == .failed,
            !isReplacing(photoId: photo.photoId), let selection = selections[photo.photoId]
        else { return false }
        return selection.manualTexts.isEmpty && !selection.skipped
    }

    private var hasDigesting: Bool {
        photos.contains { $0.status == .queued || $0.status == .processing }
    }

    var canComplete: Bool {
        loadState == .loaded && pendingUploads == 0 && !hasDigesting && !isCompleting && !isSaving
    }

    /// 넘겨 볼 사진이 한 장도 없을 때 본문에 보일 안내. 서버에 등록만 되고 이 기기 큐에 없는 사진은
    /// 다른 기기(또는 지우기 전 설치)에서 찍은 것이라 여기서 올릴 수 없다.
    var emptyState: ReviewEmptyState? {
        guard loadState == .loaded, photos.isEmpty else { return nil }
        return pendingUploads > 0 ? .uploading : .notUploaded
    }

    /// 사진 줄 아래 "사진 N장 중 찍을 때 고른 사진 M장". 찍을 때 고른 사진이 없으면 nil.
    var capturePickSummary: String? {
        let picked = photos.count { capturePicks[$0.photoId] != nil }
        guard picked > 0 else { return nil }
        return String(localized: .reviewCapturePickSummary(photos.count, picked))
    }

    var completeHint: String? {
        if pendingUploads > 0 { return String(localized: .reviewCompleteHintUploading) }
        if hasDigesting { return String(localized: .reviewCompleteHintDigesting) }
        return nil
    }

    func selection(photoId: String) -> PhotoSelection? {
        selections[photoId]
    }

    var nextButtonText: String {
        // 넘겨 볼 사진이 없으면 남길 문장도 없다.
        // 남길 문장 수는 앞 사진까지 합한 값이 아니라 틀리기 쉬워 버튼에 쓰지 않는다.
        guard isLastStep else { return String(localized: .reviewNextPhoto) }
        if isPractice { return String(localized: .reviewClose) }
        return scanMode == .drawer ? String(localized: .reviewKeepInDrawer) : String(localized: .reviewFinish)
    }

    /// 갈 다음 사진이 없어 주 버튼이 "마치기"인지.
    var isLastStep: Bool {
        nextIndex == nil
    }

    /// "다음 사진"이 갈 자리. 다 읽음·못 읽음 사진 중 아직 안 본 첫 사진, 없으면 바로 다음 자리.
    private var nextIndex: Int? {
        if let unseen = firstUnseenIndex(excluding: index) { return unseen }
        return index < photos.count - 1 ? index + 1 : nil
    }

    private func firstUnseenIndex(excluding excluded: Int?) -> Int? {
        photos.indices.first { offset in
            offset != excluded && Self.isSelectable(photos[offset]) && !seenPhotoIds.contains(photos[offset].photoId)
        }
    }

    private func markCurrentSeen() {
        guard let photo = current, Self.isSelectable(photo) else { return }
        seenPhotoIds.insert(photo.photoId)
    }

    /// 지금 사진의 AI 추천 자리. 다 읽은 사진만 받을 수 있다.
    var recommendSlot: ReviewRecommendSlot {
        guard let current, current.status == .ready, !isReplacing(photoId: current.photoId) else { return .hidden }
        if requestingRecommendPhotoIds.contains(current.photoId) { return .pending }
        switch current.recommendation {
        case .none: return .button
        case .pending: return .pending
        case .done: return current.recommended.isEmpty ? .notFound : .hidden
        case .unavailable, .unknown: return .hidden
        }
    }

    /// 지금 사진의 받기 실패 문구.
    var recommendError: String? {
        current.flatMap { recommendErrors[$0.photoId] }
    }

    /// "AI 추천 받기". 누르면 바로 고르는 중 줄로 바뀌고, 서버가 고르는 동안 `pollAfterMs`로 다시 받는다.
    /// 결과를 기다리지 않고 다른 사진으로 넘어가거나 마칠 수 있다. 실패하면 버튼으로 돌아가고 곁에 문구.
    func requestRecommendation() async {
        // 연습 자리는 서버에 아무것도 보내지 않는다.
        guard !isPractice, let photo = current, recommendSlot == .button else { return }
        let photoId = photo.photoId
        recommendErrors[photoId] = nil
        requestingRecommendPhotoIds.insert(photoId)
        defer { requestingRecommendPhotoIds.remove(photoId) }
        do {
            let state = try await recommendAPI.requestRecommendation(sessionId: sessionId, photoId: photoId)
            guard state == .pending || state == .done else { return }
            // 이미 끝났어도 고르는 중으로 두고 다시 받는다. 받은 추천은 도착처럼 하나씩 드러난다.
            requestedRecommendPhotoIds.insert(photoId)
            if let found = photos.firstIndex(where: { $0.photoId == photoId }), photos[found].recommendation == .none {
                photos[found].recommendation = .pending
            }
        } catch {
            recommendErrors[photoId] = ErrorText.message(for: error)
            return
        }
        if isFetching {
            refetchAfterFetch = true
        } else {
            await fetch(conditional: false)
        }
    }

    /// 지금 사진에 막 도착해 하나씩 드러낼 추천이 있으면 그 사진 ID. 화면의 `.task(id:)`가 본다.
    var revealingPhotoId: String? {
        guard let photoId = current?.photoId, !(hiddenRecommendations[photoId] ?? []).isEmpty else { return nil }
        return photoId
    }

    /// 막 도착한 추천을 `revealStep` 간격으로 하나씩 드러낸다(자리 표시 줄이 사라진 뒤 차례로). 취소되면 남은 것을 바로 보인다.
    func revealArrivedRecommendations() async {
        guard let photoId = revealingPhotoId else { return }
        while !(hiddenRecommendations[photoId] ?? []).isEmpty {
            try? await Task.sleep(for: revealStep)
            if Task.isCancelled { break }
            hiddenRecommendations[photoId]?.removeFirst()
        }
        hiddenRecommendations[photoId] = nil
    }

    /// 표시도 추천도 없는 다 읽은 사진이고 그 페이지 문장이 있으면, 누르지 않아도 그 페이지의 전체 문장을 펼친 채로 고른다.
    /// 추천이 오면(추천 줄이 생기면) 지금처럼 추천 줄과 펼침 줄 모양으로 돌아간다. 고른 문장은 그대로 둔다.
    var opensPageSentences: Bool {
        guard let current, current.status == .ready, !isReplacing(photoId: current.photoId) else { return false }
        return current.marked.isEmpty && current.recommended.isEmpty && current.otherSentenceCount > 0
    }

    var showsKeySentences: Bool {
        guard let current, current.status == .ready else { return false }
        return current.marked.isEmpty
    }

    func pageText(photoId: String) -> String {
        if isSample { return String(localized: .reviewSamplePage) }
        guard let page = photos.first(where: { $0.photoId == photoId })?.pageNumber else {
            return String(localized: .reviewAddPage)
        }
        return String(localized: .reviewPage(String(page)))
    }

    // MARK: 불러오기

    func onAppear() async {
        isVisible = true
        if focusPhotoId == nil, let uploadQueue {
            capturePicks = await uploadQueue.capturePicks(sessionId: sessionId)
        }
        await refreshUploads()
        await fetch(conditional: false)
        // 다시 찍어 올리는 사진은 목록을 받은 뒤에야 자리를 안다. 띠가 처음부터 그 자리를 올리는 중으로 보이게.
        await refreshUploads(allowRefetch: false)
        await completeChosenDrawerIfPicked()
    }

    /// 서랍에서 책을 정해 열었다. 서랍에 넣을 때 고른 문장이 있으면 한 번 바로 마친다(결산으로).
    /// 고른 문장이 없는 묶음(문장 고르기 전에 넣은 묶음)은 여기서 고른다.
    private func completeChosenDrawerIfPicked() async {
        guard waitsForChosenComplete else { return }
        let picked = photos.contains { photo in
            guard let draft = photo.draft else { return false }
            return !draft.selections.isEmpty || !draft.manualTexts.isEmpty
        }
        if !triedChosenComplete, canComplete, picked {
            triedChosenComplete = true
            await complete()
            // 결산으로 갔으면 이 화면은 흐려지며 사라진다. 고르기 화면을 다시 그리지 않는다.
            if didRouteToSummary { return }
        }
        // 고른 문장이 없거나(고르기 전에 넣은 묶음) 마치지 못했다. 고르기 화면을 보인다.
        DSMotion.perform { waitsForChosenComplete = false }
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
        await refreshUploads(allowRefetch: true)
    }

    private func refreshUploads(allowRefetch: Bool) async {
        refreshGeneration += 1
        let generation = refreshGeneration
        let pending = await uploadQueue?.pendingCount(sessionId: sessionId) ?? 0
        // 옛 사진이 목록에 남아 있는 동안은 큐 단계와 상관없이 그 자리를 "올리는 중"으로 둔다.
        let listed = Set(photos.map(\.photoId))
        var found: [String: URL] = [:]
        var refetch = false
        var replacingPending = 0
        if let uploadQueue {
            for meta in await uploadQueue.items() where meta.sessionId == sessionId {
                guard let replaced = meta.replacesPhotoId, listed.contains(replaced) else { continue }
                found[replaced] = await uploadQueue.photoDirectory(key: meta.key)
                    .appending(path: UploadQueue.photoFile)
                if meta.state != .uploaded { replacingPending += 1 }
                if allowRefetch, meta.state == .uploaded, !refetchedReplacementKeys.contains(meta.key) {
                    refetchedReplacementKeys.insert(meta.key)
                    refetch = true
                }
            }
        }
        guard generation == refreshGeneration else { return }
        pendingUploads = pending
        tailUploads = max(pending - replacingPending, 0)
        replacements = found
        // 받은 뒤 올라간 사진이 있으면 서버에서 그 사진이 `registered`를 지났다. pollAfterMs가 없어도 다시 받는다.
        if pending < uploadsAtFetch { refetch = true }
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
        await fetchOnce(conditional: conditional)
        // 받는 동안 추천 받기가 끝났으면 그 요청 뒤의 목록을 한 번 더 받는다.
        if refetchAfterFetch {
            refetchAfterFetch = false
            await fetchOnce(conditional: false)
        }
    }

    private func fetchOnce(conditional: Bool) async {
        uploadsAtFetch = pendingUploads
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
        let wasRecommending = Set(photos.filter { $0.status == .ready && $0.recommendation == .pending }.map(\.photoId))
        photos = review.photos
            .filter { $0.status != .registered && (focusPhotoId == nil || $0.photoId == focusPhotoId) }
            .sorted { $0.shotOrder < $1.shotOrder }
        // 받기를 누른 사진은 늦게 온 옛 응답(`none`)이어도 고르는 중으로 둔다.
        for offset in photos.indices
        where photos[offset].recommendation == .none && requestedRecommendPhotoIds.contains(photos[offset].photoId) {
            photos[offset].recommendation = .pending
        }
        let arrived = photos.filter { wasRecommending.contains($0.photoId) && $0.recommendation == .done }
        progress = review.progress
        pollAfterMs = review.pollAfterMs
        // 서버 목록에서 옛 사진이 빠졌으면 그 자리는 이제 서버 상태를 따른다.
        let listed = Set(photos.map(\.photoId))
        replacements = replacements.filter { listed.contains($0.key) }
        // 처음 받은 사진만 처음 선택을 만든다. 이미 고르던 것은 그대로.
        for photo in photos where selections[photo.photoId] == nil && Self.isSelectable(photo) {
            var selection = PhotoSelection(photo: photo)
            // 예시 책 체험은 열 때마다 처음 모습(표시한 문장만 고름)으로 시작한다.
            // 앞서 고르다 닫은 것(서버 draft)이 남으면 안내 단계와 화면이 어긋나 막힌다.
            if isSample {
                selection.ranges = photo.marked.map { ReviewRange(start: $0.start, end: $0.end) }
                    .sorted { $0.start < $1.start }
                selection.manualTexts = []
                selection.skipped = false
            }
            savedSelections[photo.photoId] = selection
            // 서버 draft가 없으면 찍을 때 고른 것으로 시작한다. 저장한 값과 달라 사진을 떠날 때 저장된다.
            if photo.draft == nil, photo.status == .ready, let picked = capturePicks[photo.photoId] {
                var preselected = selection
                preselected.ranges = picked.sorted { $0.start < $1.start }
                selections[photo.photoId] = preselected
            } else {
                selections[photo.photoId] = selection
            }
        }
        if let currentId, let found = photos.firstIndex(where: { $0.photoId == currentId }) {
            index = found
        } else if currentId == nil {
            // 열 때: 다 읽은(또는 못 읽은) 사진 중 아직 안 본 첫 사진. 모두 읽는 중이면 1번째 사진.
            index = firstUnseenIndex(excluding: nil) ?? 0
        } else {
            index = min(index, max(photos.count - 1, 0))
        }
        // 보던 사진이 이제 다 읽혔으면 본 사진으로 친다.
        markCurrentSeen()
        arrive(recommendationsFor: arrived)
    }

    /// 추천을 고르던 사진에 추천이 왔다(없으면 고르는 중 줄이 "찾지 못했어요"로 바뀐다). 받아 둔 문장의 추천 꼬리표를
    /// 고치고, 지금 보는 사진이면 카드를 숨겨 두었다가 하나씩 드러낸다. 다른 사진이면 움직임 없이 값만 바뀐다.
    /// 고른 문장은 그대로이고 꼬리표만 붙는다(추천을 미리 고르지 않는다).
    private func arrive(recommendationsFor arrived: [ReviewPhoto]) {
        for photo in arrived {
            let ranges = photo.recommended.map { ReviewRange(start: $0.start, end: $0.end) }
            if var cached = sentencesByPhoto[photo.photoId] {
                for offset in cached.indices {
                    let idx = cached[offset].idx
                    cached[offset].recommended = ranges.contains { $0.start <= idx && idx <= $0.end }
                }
                sentencesByPhoto[photo.photoId] = cached
            }
            if photo.photoId == current?.photoId, !ranges.isEmpty {
                hiddenRecommendations[photo.photoId] = ranges
            }
        }
    }

    private static func isSelectable(_ photo: ReviewPhoto) -> Bool {
        [.ready, .lowOcr, .failed].contains(photo.status)
    }

    // MARK: 넘기기(저장은 단위 11)

    func showNext() {
        guard index < photos.count - 1 else { return }
        move(to: index + 1)
    }

    func showPrevious() {
        guard index > 0 else { return }
        move(to: index - 1)
    }

    private func move(to target: Int) {
        guard photos.indices.contains(target), target != index else { return }
        leaveCurrent()
        // 사진 카드와 문장이 넘긴 쪽에서 들어온다(DSMotion "되짚어 보기 사진 넘김").
        DSMotion.perform(DSMotion.gentle) {
            movedForward = target > index
            index = target
        }
        markCurrentSeen()
    }

    /// 사진을 떠날 때. 나눈 기록은 버리고 범위만 남긴다(REV-05).
    private func leaveCurrent() {
        if let photoId = current?.photoId {
            splitRecords[photoId] = nil
            pieces[photoId] = nil
            hiddenRecommendations[photoId] = nil
        }
        isShowingOtherSentences = false
    }

    // MARK: 고르기(REV-02~06·10·14)

    private func changeCurrent(_ change: (inout PhotoSelection) -> Void) {
        guard let photoId = current?.photoId, var selection = selections[photoId] else { return }
        // 바꾸기 전 범위도 조각으로 남긴다. 다시 들어와 끈 줄이 목록에서 사라지지 않게.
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
            guard await fetchSentences(photoId: photoId) else { return }
        }
        guard current?.photoId == photoId else { return }
        isShowingOtherSentences = true
    }

    func hideOtherSentences() {
        isShowingOtherSentences = false
    }

    func tapSentence(idx: Int) {
        changeCurrent { $0.tap(idx) }
    }

    /// 묶음 가위: 이 문장 뒤에서 나눈다.
    func cut(_ range: ReviewRange, after idx: Int) {
        split(range, after: [idx])
    }

    /// 두 고른 줄 사이의 "묶기".
    /// 두 줄에 남긴 울림은 묶음에 옮긴다(둘 다 있으면 큰 쪽).
    func join(_ left: ReviewRange, _ right: ReviewRange) {
        let kept = [level(for: left), level(for: right)].compactMap { $0 }.max()
        changeCurrent { $0.join(left, right) }
        if let kept, let photoId = current?.photoId {
            levelRatings[Self.levelKey(photoId: photoId, range: ReviewRange(start: left.start, end: right.end))] = kept
        }
    }

    /// 펼친 목록 줄: 문장 순서대로, 고른 범위는 한 줄로 묶는다.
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

    /// 묶음 안에 표시한 문장이 하나라도 있으면 그 태그를 둔다. 앞 문장이 붙어도 잃지 않게.
    private static func tag(for sentences: [ReviewSentence]) -> String? {
        if sentences.contains(where: \.marked) { return String(localized: .reviewTagMarked) }
        if sentences.contains(where: \.recommended) { return String(localized: .reviewTagRecommended) }
        return nil
    }

    /// 지금 사진 문장(나누기 자리 고르기, 나뉜 줄 글). 받은 적 없으면 받는다.
    @discardableResult
    func loadSentences() async -> Bool {
        guard let photoId = current?.photoId else { return false }
        if sentencesByPhoto[photoId] != nil { return true }
        return await fetchSentences(photoId: photoId)
    }

    /// 문장을 받는다. 받으면 연결 안내를 지운다.
    /// 화면의 `.task`가 취소돼 끊긴 요청은 연결 실패가 아니므로 안내를 띄우지 않는다.
    /// 같은 사진 문장을 다른 요청이 먼저 받았으면 이 요청의 실패도 안내하지 않는다.
    private func fetchSentences(photoId: String) async -> Bool {
        do {
            sentencesByPhoto[photoId] = try await sentencesAPI.sentences(photoId: photoId)
            if message == ErrorText.offline || message == ErrorText.retryLater { message = nil }
            return true
        } catch {
            if sentencesByPhoto[photoId] != nil { return true }
            if Task.isCancelled || Self.isCancellation(error) { return false }
            message = ErrorText.message(for: error)
            return false
        }
    }

    private static func isCancellation(_ error: any Error) -> Bool {
        if error is CancellationError { return true }
        if case APIError.network(.cancelled) = error { return true }
        return false
    }

    func sentences(in range: ReviewRange) -> [ReviewSentence] {
        otherSentences.filter { $0.idx >= range.start && $0.idx <= range.end }
    }

    /// 화면 줄: 선택 범위와, 그와 겹치지 않는 표시·추천 묶음. `start` 순.
    var rows: [ReviewRow] {
        guard let photo = current, let selection = selections[photo.photoId] else { return [] }
        // 막 도착해 아직 드러내지 않은 추천은 없는 것처럼 둔다(하나씩 흐려지며 나타나게).
        let hidden = hiddenRecommendations[photo.photoId] ?? []
        let known: [(ReviewRange, String, ReviewRow.Kind)] =
            photo.marked.map { (ReviewRange(start: $0.start, end: $0.end), $0.text, .marked) }
            + photo.recommended.map { (ReviewRange(start: $0.start, end: $0.end), $0.text, ReviewRow.Kind.recommended) }
            .filter { !hidden.contains($0.0) }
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
            // 일부만 고른 묶음: 남은 문장을 이어진 덩어리로 보인다. 나눈 뒤 나갔다 와도 사라지지 않게.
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

    /// 직접 쓴 문장을 고친다. 개수는 그대로라 개수 한도는 보지 않는다.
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
        shiftManualLevels(removedAt: index)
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
        guard !isPractice, Self.isValidPageNumber(text), !savingPagePhotoIds.contains(photoId) else { return }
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
        } catch {
            pageSaveError = ErrorText.message(for: error)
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
        // 연습 자리는 끝난 세션이다. 서버에 보내지 않는다.
        guard !isPractice else { return .saved }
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
        } catch  where ServerErrorCode(error) == .sessionClosed {
            onClose()
            return .sessionClosed
        } catch APIError.server(422, _, _) {
            await fetch(conditional: false)
            return .reloaded
        } catch  where [.reviewNotReady, .invalidState].contains(ServerErrorCode(error)) {
            await fetch(conditional: false)
            return .reloaded
        } catch {
            message = ErrorText.failed(.save)
            return .failed
        }
    }

    func next() async {
        guard !isSaving, !isCompleting else { return }
        guard nextIndex != nil else {
            await complete()
            return
        }
        guard await saveCurrent() == .saved, let target = nextIndex else { return }
        move(to: target)
    }

    /// 사진 띠의 칸을 눌렀을 때. 지금 사진을 저장한 뒤 그 사진으로 간다.
    func select(photoId: String) async {
        guard !isSaving, !isCompleting, current?.photoId != photoId,
            photos.contains(where: { $0.photoId == photoId })
        else { return }
        guard await saveCurrent() == .saved, let target = photos.firstIndex(where: { $0.photoId == photoId })
        else { return }
        move(to: target)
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
        if let target = nextIndex { move(to: target) }
    }

    func closeReview() async {
        guard !isSaving, !isCompleting else { return }
        if isPractice {
            onClose()
            return
        }
        if scanMode != nil {
            showsScanCloseConfirm = true
            return
        }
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

    /// 스캔 ✕의 "남기고 닫기". 고른 데까지 마친다. 아직 올라가거나 읽는 중인 사진이 있어 마칠 수 없으면,
    /// 지금 사진을 저장하고 닫는다(서랍 묶음은 서랍으로, 책 세션은 이어서 하기로 남는다).
    func confirmScanClose() async {
        showsScanCloseConfirm = false
        guard !canComplete else {
            await complete()
            return
        }
        guard await saveCurrent() == .saved else { return }
        if scanMode == .drawer {
            onKeptInDrawer(sessionId)
        } else {
            onClose()
        }
    }

    func complete() async {
        // 연습 자리의 주 버튼은 "닫기"다. 마치기를 보내지 않는다.
        if isPractice {
            onClose()
            return
        }
        guard canComplete else { return }
        isCompleting = true
        defer { isCompleting = false }
        let saved = await saveCurrentWhileCompleting()
        guard saved, await savePickedPhotos() else { return }
        if scanMode == .drawer {
            // 책이 없어 문장을 만들지 않는다. 고른 것은 임시 저장에 두고 서랍에서 책을 기다린다.
            onKeptInDrawer(sessionId)
            return
        }
        let key = await uploadQueue?.completeKey(sessionId: sessionId) ?? UUID().uuidString.lowercased()
        do {
            let completion = try await saveAPI.finishReview(sessionId: sessionId, idempotencyKey: key)
            await uploadQueue?.clearCompleteKey(sessionId: sessionId)
            message = nil
            // 고르면서 남긴 울림을 방금 확정한 문장에 저장하고 바로 다음 단계로 간다.
            await saveLevels(highlightIds: completion.highlightIds)
            didRouteToSummary = true
            onRoute(.summary(sessionId: sessionId))
        } catch APIError.network {
            message = ErrorText.offline
        } catch  where ServerErrorCode(error) == .idempotencyInProgress {
            message = ErrorText.message(for: error)
        } catch  where [.reviewNotReady, .invalidState].contains(ServerErrorCode(error)) {
            await fetch(conditional: false)
        } catch  where ServerErrorCode(error) == .sessionNoBook {
            // 책 없는 세션(서랍 묶음)이다. 앱을 다시 켜 스캔 표시를 잃었어도 서랍에 넣는다.
            onKeptInDrawer(sessionId)
        } catch  where ServerErrorCode(error) == .sessionClosed {
            // 다른 기기에서 마쳤다. 이 세션 키는 더 쓰지 않는다.
            await uploadQueue?.clearCompleteKey(sessionId: sessionId)
            onClose()
        } catch {
            message = ErrorText.failed(.complete)
        }
    }

    /// 마치기 안의 저장. `isCompleting` 동안이라 `isSaving` 막기를 따로 둔다.
    private func saveCurrentWhileCompleting() async -> Bool {
        // 예시 책 체험은 무엇을 고르든 문장 3개를 한 문장씩 남긴다. 문장 탭에서 넘겨 볼 문장이 늘 3개 있다.
        if isSample, let photo = current, Self.isSelectable(photo), var fixed = selections[photo.photoId] {
            fixed.ranges = Self.sampleKeeps(photo)
            fixed.manualTexts = []
            fixed.skipped = false
            return await saveCurrent(overriding: fixed) == .saved
        }
        return await saveCurrent() == .saved
    }

    /// 예시 책에 남길 문장: 표시한 문장, AI 추천 문장, 그 밖의 첫 문장. 번호가 아니라 문장 종류로 고른다.
    static func sampleKeeps(_ photo: ReviewPhoto) -> [ReviewRange] {
        let marked = photo.marked.first?.start
        let recommended = photo.recommended.first?.start
        let taken = Set(
            photo.marked.flatMap { Array($0.start...$0.end) } + photo.recommended.flatMap { Array($0.start...$0.end) })
        let other = (0..<photo.sentenceCount).first { !taken.contains($0) }
        return Set([marked, recommended, other].compactMap { $0 }).sorted().map { ReviewRange(start: $0, end: $0) }
    }

    /// 찍을 때 고른 사진 중 아직 저장하지 않은 것(넘겨 보지 않은 사진)을 마치기 전에 저장한다. 하나라도 실패하면 머문다.
    private func savePickedPhotos() async -> Bool {
        for photo in photos where capturePicks[photo.photoId] != nil && Self.isSelectable(photo) {
            guard let selection = selections[photo.photoId], selection != savedSelections[photo.photoId] else {
                continue
            }
            let draft = ReviewDraftRequest(
                selections: selection.ranges, manualTexts: selection.manualTexts, skipped: selection.skipped)
            do {
                try await saveAPI.saveDraft(sessionId: sessionId, photoId: photo.photoId, draft: draft)
                savedSelections[photo.photoId] = selection
            } catch {
                message = ErrorText.failed(.save)
                return false
            }
        }
        return true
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
        case .uploading: String(localized: .reviewEmptyUploadingTitle)
        case .notUploaded: String(localized: .reviewEmptyNotUploadedTitle)
        }
    }

    var detail: String {
        switch self {
        case .uploading: String(localized: .reviewEmptyUploadingDetail)
        case .notUploaded: String(localized: .reviewEmptyNotUploadedDetail)
        }
    }
}

/// 사진 띠 칸의 상태.
enum ReviewStripStatus: Equatable {
    case done
    case reading
    case unreadable
    case uploading

    var text: String {
        switch self {
        case .done: String(localized: .reviewStripDone)
        case .reading: String(localized: .reviewStripReading)
        case .unreadable: String(localized: .reviewStripUnreadable)
        case .uploading: String(localized: .reviewStripUploading)
        }
    }
}

/// 사진 띠의 칸 하나. 올리는 중 끝 칸은 `photoId`가 없어 누를 수 없다.
struct ReviewStripCell: Identifiable, Equatable {
    /// 사진은 photoId, 올리는 중 칸은 "upload-<n>".
    let id: String
    /// 띠 자리, 1부터.
    let order: Int
    let photoId: String?
    let status: ReviewStripStatus
    let isCurrent: Bool
    /// 찍을 때 문장을 고른 사진. 칸에 체크를 단다.
    var pickedAtCapture = false

    var isSelectable: Bool { photoId != nil }

    /// VoiceOver가 읽는 "2번째 사진, 다 읽음". 찍을 때 고른 사진은 끝에 "찍을 때 고름".
    var accessibilityLabel: String {
        pickedAtCapture
            ? String(localized: .reviewStripCellPicked(order, status.text))
            : String(localized: .reviewStripCell(order, status.text))
    }
}

// MARK: 고르는 자리의 울림(시안 G)

extension ReviewModel {
    /// 고른 줄의 울림 키. 사진과 범위로 정한다.
    private static func levelKey(photoId: String, range: ReviewRange) -> String {
        "\(photoId)|r\(range.start)-\(range.end)"
    }

    /// 직접 쓴 문장의 울림 키. 사진 안 순서로 정한다.
    private static func levelKey(photoId: String, manualIndex: Int) -> String {
        "\(photoId)|m\(manualIndex)"
    }

    /// 지금 사진에서 고른 줄의 울림. 안 골랐으면 nil.
    func level(for range: ReviewRange) -> Int? {
        guard let photoId = current?.photoId else { return nil }
        return levelRatings[Self.levelKey(photoId: photoId, range: range)]
    }

    /// 지금 사진에서 직접 쓴 문장의 울림. 안 골랐으면 nil.
    func level(manualIndex: Int) -> Int? {
        guard let photoId = current?.photoId else { return nil }
        return levelRatings[Self.levelKey(photoId: photoId, manualIndex: manualIndex)]
    }

    /// 고른 줄의 울림을 고른다. 같은 단계를 다시 누르면 지운다.
    func setLevel(_ level: Int, for range: ReviewRange) {
        guard let photoId = current?.photoId else { return }
        setLevel(level, key: Self.levelKey(photoId: photoId, range: range))
    }

    /// 직접 쓴 문장의 울림을 고른다. 같은 단계를 다시 누르면 지운다.
    func setLevel(_ level: Int, manualIndex: Int) {
        guard let photoId = current?.photoId else { return }
        setLevel(level, key: Self.levelKey(photoId: photoId, manualIndex: manualIndex))
    }

    private func setLevel(_ level: Int, key: String) {
        DSMotion.perform(DSMotion.press) {
            if levelRatings[key] == level {
                levelRatings[key] = nil
            } else {
                levelRatings[key] = level
            }
        }
    }

    /// 직접 쓴 문장을 지우면 뒤 문장의 울림을 한 칸씩 당긴다.
    fileprivate func shiftManualLevels(removedAt index: Int) {
        guard let photoId = current?.photoId else { return }
        let count = selection(photoId: photoId)?.manualTexts.count ?? 0
        levelRatings[Self.levelKey(photoId: photoId, manualIndex: index)] = nil
        for later in index..<count {
            levelRatings[Self.levelKey(photoId: photoId, manualIndex: later)] =
                levelRatings[Self.levelKey(photoId: photoId, manualIndex: later + 1)]
        }
        levelRatings[Self.levelKey(photoId: photoId, manualIndex: count)] = nil
    }

    /// 서버가 마치기 응답에 주는 순서(사진 `shotOrder` → 범위 시작, 직접 입력은 그 사진 끝)대로 고른 줄의 키를 늘어놓는다.
    private var confirmedLevelKeys: [String] {
        photos.flatMap { photo -> [String] in
            guard let selection = selections[photo.photoId], !selection.skipped else { return [] }
            let ranges = selection.ranges.sorted { $0.start < $1.start }
                .map { Self.levelKey(photoId: photo.photoId, range: $0) }
            let manuals = selection.manualTexts.indices.map { Self.levelKey(photoId: photo.photoId, manualIndex: $0) }
            return ranges + manuals
        }
    }

    /// 방금 확정한 문장에 고른 울림을 저장한다. 줄 수가 응답과 다르면 어느 줄이 어느 문장인지 알 수 없어 저장하지 않는다.
    /// 하나라도 실패하면 나머지는 이어 저장하고, 실패 캡슐을 한 번 띄운다.
    fileprivate func saveLevels(highlightIds: [String]) async {
        let keys = confirmedLevelKeys
        guard keys.count == highlightIds.count else { return }
        var failure: (any Error)?
        for (key, highlightId) in zip(keys, highlightIds) {
            guard let rating = levelRatings[key] else { continue }
            do {
                try await saveFeeling(highlightId, rating)
            } catch {
                failure = failure ?? error
            }
        }
        if let failure {
            showFailureNotice(ErrorText.message(for: failure, failed: .save))
        }
    }
}
