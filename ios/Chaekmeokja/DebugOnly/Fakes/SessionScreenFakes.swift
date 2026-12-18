import APIClient
import Foundation
import UIKit

/// `-screen`으로 독서 세션 화면(독서 중, 촬영, 되짚어 보기)과 책 고르기 시트를 열 때 쓰는 가짜.
/// 테스트의 가짜(`ReadingFakes`, `ReviewLoadFakes`, `CaptureFakes`)는 호출 기록과 문을 갖고 테스트 폴더에 있다.
/// 여기 것은 정해 둔 값만 돌려준다.

/// `GET /sessions/{id}`. 열린 세션 하나를 늘 돌려준다.
struct ScreenSessionReadingAPI: SessionReadingAPI {
    let session: ReadingSession

    func session(id: String) async throws -> ReadingSession { session }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        var ended = session
        ended.status = .reviewing
        ended.endedAt = endedAt
        return ended
    }
}

/// `GET /sessions/{id}/review`. 늘 같은 응답(304 없음).
struct ScreenReviewAPI: ReviewAPI {
    let review: SessionReview

    func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch {
        .fresh(review, etag: nil)
    }
}

/// 되짚어 보기 임시 저장과 마치기. 마치기는 늘 결산으로 간다(`-state fullFlow`).
struct ScreenReviewSaveAPI: ReviewSaveAPI {
    func saveDraft(sessionId: String, photoId: String, draft: ReviewDraftRequest) async throws {}

    func completeReview(sessionId: String, idempotencyKey: String) async throws {}
}

/// `GET /photos/{id}/sentences`. 어느 사진이든 같은 문장.
struct ScreenReviewSentencesAPI: ReviewSentencesAPI {
    let sentences: [ReviewSentence]

    func sentences(photoId: String) async throws -> [ReviewSentence] { sentences }
}

/// 원본 사진 주소와 쪽수 바꾸기. 주소는 받지 않고 `ScreenImageFetcher`가 그림을 만든다.
struct ScreenPhotosAPI: PhotosAPI {
    func imageURL(photoId: String) async throws -> PhotoImageURL {
        PhotoImageURL(
            url: URL(string: "https://example.invalid/photos/\(photoId)")!,
            expiresAt: Date().addingTimeInterval(3600))
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? { page }
}

/// 사진 받기 대신 책 한 쪽처럼 보이는 JPEG를 그린다.
struct ScreenImageFetcher: ImageDataFetching {
    func data(from url: URL) async throws -> Data {
        await SessionScreenFixtures.pageImage()
    }
}

/// `GET /books`. 상태마다 넣은 쪽 하나를 늘 돌려준다.
struct ScreenBooksAPI: BooksAPI {
    let reading: BookPage
    let finished: BookPage

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        status == .finished ? finished : reading
    }
}

/// 카메라 권한은 허용으로 둔다. 시뮬레이터에는 카메라가 없어 촬영 화면은 카메라 없음 안내를 띄운다.
struct ScreenCameraAccess: CameraAccess {
    func authorization() async -> CameraAuthorization { .authorized }
    func requestAccess() async -> Bool { true }
}

enum SessionScreenFixtures {
    static let bookTitle = PromoFixtures.isOn ? PromoFixtures.bookTitle : "아주 작은 습관의 힘"

    /// 다 읽은 책 한 권.
    static let finishedBooks = BookPage(
        items: [Book(id: "bk_F", title: "어린 왕자", author: "앙투안 드 생텍쥐페리", highlightCount: 5)],
        nextCursor: nil)

    /// 30분 전에 시작한 열린 세션. 사진 2장.
    static func session(id: String) -> ReadingSession {
        ReadingSession(
            id: id, bookId: "bk_1", status: .open, startedAt: Date().addingTimeInterval(-30 * 60), endedAt: nil,
            photoCount: 2)
    }

    /// 한 쪽의 문장 idx 1~8. 3·4는 표시, 6은 추천.
    static let sentences: [ReviewSentence] =
        (PromoFixtures.isOn
        ? PromoFixtures.sentences
        : [
            "습관은 복리로 쌓인다",
            "매일 1퍼센트씩 나아지면 1년 뒤에는 37배가 된다",
            "성공은 매일 반복한 작은 습관의 결과다",
            "목표가 아니라 시스템에 집중하라",
            "결과가 늦게 나타나는 것을 잠재력의 고원이라 부른다",
            "정체성을 바꾸는 것이 가장 효과적인 변화다",
            "작은 행동 하나가 내가 어떤 사람인지 증명한다",
            "환경이 동기보다 강하다",
        ]).enumerated().map { offset, text in
            let idx = offset + 1
            return ReviewSentence(idx: idx, text: text, marked: idx == 3 || idx == 4, recommended: idx == 6)
        }

    /// 사진 두 장, 둘 다 다 읽음. 표시한 문장, 추천 문장, 다른 문장이 있다.
    static func review(sessionId: String) -> SessionReview {
        let photos = [
            photo("ph_1", shotOrder: 1, page: 132, marked: 3...4, recommended: 6),
            photo("ph_2", shotOrder: 2, page: 133, marked: 1...1, recommended: nil),
        ]
        return SessionReview(
            sessionId: sessionId, status: "reviewing", photos: photos,
            progress: ReviewProgress(ready: photos.count, total: photos.count), pollAfterMs: nil)
    }

    private static func photo(
        _ photoId: String, shotOrder: Int, page: Int, marked: ClosedRange<Int>, recommended: Int?
    ) -> ReviewPhoto {
        let markedText = sentences.filter { marked.contains($0.idx) }.map(\.text).joined(separator: " ")
        let recommendedRows = recommended.map { idx in
            [ReviewRecommended(start: idx, end: idx, text: sentences[idx - 1].text)]
        }
        let picked = marked.count + (recommendedRows?.count ?? 0)
        return ReviewPhoto(
            photoId: photoId,
            shotOrder: shotOrder,
            status: .ready,
            pageNumber: page,
            sentenceCount: sentences.count,
            otherSentenceCount: sentences.count - picked,
            marked: [
                ReviewMarked(
                    start: marked.lowerBound, end: marked.upperBound, text: markedText, markType: "highlighter")
            ],
            recommended: recommendedRows ?? []
        )
    }

    /// 흰 바탕에 회색 줄을 그은 책 한 쪽 그림.
    @MainActor
    static func pageImage() -> Data {
        let size = CGSize(width: 600, height: 800)
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            UIColor(white: 0.97, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(white: 0.75, alpha: 1).setFill()
            for line in 0..<18 {
                let width = line % 5 == 4 ? 300.0 : 480.0
                context.fill(CGRect(x: 60, y: 80 + Double(line) * 36, width: width, height: 12))
            }
        }
        return image.jpegData(compressionQuality: 0.8) ?? Data()
    }
}
