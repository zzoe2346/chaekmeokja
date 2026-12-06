import APIClient
import Foundation

/// `-screen capture -state pick…`와 `-screen review -state capturePicked`·`noMarks`가 쓰는 가짜.
/// 정해 둔 값만 돌려준다.

/// 찍은 직후 고르기의 기기 저장. 사진은 늘 다 올라가 `ph_1`이고, 고른 것은 버린다.
struct ScreenCapturePickStore: CapturePickStore {
    func uploadedPhotoId(key: String) async -> String? { "ph_1" }
    func saveCapturePick(sessionId: String, photoId: String, ranges: [ReviewRange]) async {}
    func capturePicks(sessionId: String) async -> [String: [ReviewRange]] { [:] }
}

/// 전처리 대신 책 한 쪽 그림을 또렷한 사진(흐림 점수 0.9)으로 준다.
struct ScreenPhotoProcessor: PhotoProcessing {
    func process(_ data: Data) async throws -> ProcessedPhoto {
        let jpeg = await SessionScreenFixtures.pageImage()
        return ProcessedPhoto(jpeg: jpeg, pixelWidth: 600, pixelHeight: 800, blurScore: 0.9)
    }
}

enum CapturePickScreenFixtures {
    /// 표시한 문장이 없는 쪽의 문장(표시, 추천 꼬리표 없음).
    static let unmarkedSentences: [ReviewSentence] = SessionScreenFixtures.sentences.map {
        ReviewSentence(idx: $0.idx, text: $0.text, marked: false, recommended: false)
    }

    /// 표시도 추천도 없는 다 읽은 사진.
    static func noMarksPhoto(_ photoId: String, shotOrder: Int, page: Int) -> ReviewPhoto {
        ReviewPhoto(
            photoId: photoId, shotOrder: shotOrder, status: .ready, pageNumber: page,
            sentenceCount: unmarkedSentences.count, otherSentenceCount: unmarkedSentences.count, marked: [],
            recommended: [], recommendation: .none)
    }

    /// 찍는 동안(세션 `open`)의 그 사진 하나. 상태마다 찾는 중, 다 읽음, 못 읽음, 표시 없음.
    static func review(sessionId: String, state: ScreenState) -> SessionReview {
        let photo: ReviewPhoto
        switch state {
        case .pickFinding:
            photo = ReviewPhoto(photoId: "ph_1", shotOrder: 1, status: .processing)
        case .pickUnreadable:
            photo = ReviewPhoto(photoId: "ph_1", shotOrder: 1, status: .lowOcr, pageNumber: 132)
        case .noMarks:
            photo = noMarksPhoto("ph_1", shotOrder: 1, page: 132)
        default:
            photo = SessionScreenFixtures.review(sessionId: sessionId).photos[0]
        }
        let ready = photo.status == .processing ? 0 : 1
        return SessionReview(
            sessionId: sessionId, status: "open", photos: [photo],
            progress: ReviewProgress(ready: ready, total: 1), pollAfterMs: nil)
    }

    /// 되짚어 보기 `noMarks`: 첫 사진은 표시 없음, 둘째는 표시 있음.
    static func noMarksReview(sessionId: String) -> SessionReview {
        let photos = [
            noMarksPhoto("ph_1", shotOrder: 1, page: 132),
            SessionScreenFixtures.review(sessionId: sessionId).photos[1],
        ]
        return SessionReview(
            sessionId: sessionId, status: "reviewing", photos: photos,
            progress: ReviewProgress(ready: photos.count, total: photos.count), pollAfterMs: nil)
    }

    /// 되짚어 보기 `capturePicked`: 찍을 때 ph_1에서 고른 문장(추천 6번만).
    static let picked: [ReviewRange] = [ReviewRange(start: 6, end: 6)]

    /// 기기 사진 폴더의 세션 파일에 찍을 때 고른 것을 넣어 둔다. 앱 모델의 큐가 같은 폴더를 읽는다.
    static func seedPicks(root: URL, sessionId: String) async {
        let queue = UploadQueue(
            rootDirectory: root, userId: LibraryFixtures.userA, api: NoPhotoUploadAPI(),
            uploader: NoBackgroundUploader())
        await queue.saveCapturePick(sessionId: sessionId, photoId: "ph_1", ranges: picked)
        await queue.stop()
    }
}
