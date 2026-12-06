import APIClient
import Foundation
import Observation

/// 찍을 때 고른 문장을 남기는 곳과 올라간 사진의 ID를 아는 곳. 진짜는 `UploadQueue`(세션 파일).
protocol CapturePickStore: Sendable {
    /// 다 올라간 그 큐 키 사진의 `photoId`. 아직이면 nil.
    func uploadedPhotoId(key: String) async -> String?
    func saveCapturePick(sessionId: String, photoId: String, ranges: [ReviewRange]) async
    func capturePicks(sessionId: String) async -> [String: [ReviewRange]]
}

/// 촬영 화면이 고르기 시트에 넘기는 것. 없으면 확인 카드에 "이 쪽 문장 고르기"가 없다.
struct CapturePickServices {
    let reviewAPI: any ReviewAPI
    let sentencesAPI: any ReviewSentencesAPI
    let recommendAPI: any ReviewRecommendAPI
    let photosAPI: any PhotosAPI
    let imageLoader: PhotoImageLoader
    let store: any CapturePickStore
}

/// 고르기 시트의 세 모양.
enum CapturePickPhase: Equatable {
    /// 올리는 중이거나 워커가 읽는 중. "표시한 문장을 찾고 있어요".
    case finding
    /// 다 읽음. 그 사진의 문장 카드를 고른다.
    case picking
    /// 못 읽음(`low_ocr`, `failed`). 다시 찍기를 권한다.
    case unreadable
}

/// 찍은 직후 고르기 시트(확인 카드의 "이 쪽 문장 고르기") 화면 모델.
///
/// 사진이 다 올라가 `photoId`가 생기면 되짚어 보기 조회로 그 사진의 분석 결과를 받는다. 다시 받는 간격은 서버 `pollAfterMs`를 따른다.
/// 문장 줄과 고르기 규칙은 되짚어 보기 화면 모델(`ReviewModel`)을 그 사진 하나로 좁혀 그대로 쓴다.
/// 고른 것은 서버에 저장하지 않고 기기에 남긴다(열린 세션은 임시 저장 API가 받지 않는다). 확정은 되짚어 보기 끝에서 한다.
@MainActor
@Observable
final class CapturePickModel {
    /// 확인 카드의 "N번째 사진".
    let ordinalText: String
    /// 찍은 사진(시트 위 썸네일).
    let image: Data?
    let sessionId: String
    /// 올린 뒤 받은 사진 ID. 그 전에는 nil.
    private(set) var photoId: String?
    /// 그 사진 하나로 좁힌 되짚어 보기 모델. 사진이 다 올라간 뒤 만든다.
    private(set) var review: ReviewModel?

    private let queueKey: String
    private let services: CapturePickServices
    private let config: @MainActor () -> AppConfig?
    private let now: @MainActor () -> Date

    init(
        sessionId: String,
        queueKey: String,
        ordinalText: String,
        image: Data?,
        services: CapturePickServices,
        config: @escaping @MainActor () -> AppConfig?,
        now: @escaping @MainActor () -> Date
    ) {
        self.sessionId = sessionId
        self.queueKey = queueKey
        self.ordinalText = ordinalText
        self.image = image
        self.services = services
        self.config = config
        self.now = now
    }

    /// 지금 사진. 조회 전이거나 아직 목록에 없으면 nil.
    var photo: ReviewPhoto? { review?.current }

    var phase: CapturePickPhase {
        guard let photo else { return .finding }
        switch photo.status {
        case .ready: return .picking
        case .lowOcr, .failed: return .unreadable
        case .registered, .queued, .processing, .unknown: return .finding
        }
    }

    /// 문장 카드 줄. 되짚어 보기와 같다(표시, 추천, 고른 범위).
    var rows: [ReviewRow] { review?.rows ?? [] }

    /// 지금 고른 범위.
    var selectedRanges: [ReviewRange] {
        guard let photoId else { return [] }
        return review?.selection(photoId: photoId)?.ranges ?? []
    }

    /// 고를 문장이 아예 없는 쪽인지(표시도 페이지 문장도 없음). 제목 아래 빈 자리를 안내한다.
    var isEmpty: Bool {
        phase == .picking && rows.isEmpty && !opensPageSentences && recommendSlot != .pending
    }

    /// 표시한 문장이 없으면 처음부터 그 페이지의 전체 문장을 펼친다. 되짚어 보기와 같은 규칙이다.
    var opensPageSentences: Bool { phase == .picking && (review?.opensPageSentences ?? false) }

    /// 펼친 페이지 문장 줄. 고른 이웃 문장은 한 줄로 묶인다.
    var pageRows: [ReviewPageRow] { review?.pageRows ?? [] }

    /// 펼친 목록의 문장 누르기(되짚어 보기의 다른 문장 누르기와 같다).
    func tapSentence(idx: Int) {
        review?.tapSentence(idx: idx)
    }

    /// 펼칠 문장을 받는다. 이미 받았으면 부르지 않는다.
    func loadPageSentences() async {
        await review?.loadSentences()
    }

    /// AI 추천 자리. 되짚어 보기와 같다. 서버는 읽는 중(`open`) 세션에서도 추천을 받는다.
    var recommendSlot: ReviewRecommendSlot {
        review?.recommendSlot ?? .hidden
    }

    var recommendError: String? { review?.recommendError }

    func toggle(_ range: ReviewRange) {
        review?.toggle(range)
    }

    func sentences(in range: ReviewRange) -> [ReviewSentence] {
        review?.sentences(in: range) ?? []
    }

    func requestRecommendation() async {
        guard recommendSlot == .button else { return }
        await review?.requestRecommendation()
    }

    /// 화면이 짧은 간격으로 부른다. 올라가기 전에는 큐만 보고 서버를 부르지 않는다.
    func poll() async {
        if let review {
            await review.pollIfDue()
            return
        }
        guard let photoId = await services.store.uploadedPhotoId(key: queueKey), review == nil else { return }
        self.photoId = photoId
        let model = ReviewModel(
            sessionId: sessionId,
            reviewAPI: services.reviewAPI,
            photosAPI: services.photosAPI,
            imageLoader: services.imageLoader,
            uploadQueue: nil,
            now: now,
            onClose: {},
            sentencesAPI: services.sentencesAPI,
            config: config,
            recommendAPI: services.recommendAPI,
            focusPhotoId: photoId
        )
        review = model
        await model.onAppear()
    }

    /// 고른 것을 기기에 남긴다.
    func save() async {
        guard phase == .picking, let photoId else { return }
        await services.store.saveCapturePick(sessionId: sessionId, photoId: photoId, ranges: selectedRanges)
    }
}

extension CapturePickModel: CustomStringConvertible {
    nonisolated var description: String { "CapturePickModel" }
}

extension AppModel {
    /// 독서 중 촬영의 고르기 시트가 쓰는 것. 사진 큐가 없으면(로그인 전) 고르기도 없다.
    var capturePickServices: CapturePickServices? {
        guard let uploadQueue else { return nil }
        return CapturePickServices(
            reviewAPI: reviewAPI, sentencesAPI: reviewSentencesAPI, recommendAPI: reviewRecommendAPI,
            photosAPI: photosAPI, imageLoader: photoLoader, store: uploadQueue)
    }
}
