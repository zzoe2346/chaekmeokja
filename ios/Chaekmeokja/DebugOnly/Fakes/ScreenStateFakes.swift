import APIClient
import Foundation

/// `-screen X -state Y`(`ScreenState`)가 쓰는 가짜. 정해 둔 값만 돌려준다.

/// `POST /books`. 늘 같은 책이 있다고 답한다(409 `BOOK_DUPLICATE`, `details.bookId`).
struct ScreenDuplicateBookAddAPI: BookAddAPI {
    func addBook(title: String, author: String?) async throws -> Book {
        throw BookAddError.duplicate(existingBookId: "bk_1")
    }
}

/// 사진 등록. `delay` 뒤 409 `PHOTO_LIMIT_REACHED`로 답한다. 독서 중 화면이 큐를 듣기 시작한 뒤에 오게 늦춘다.
struct ScreenPhotoLimitUploadAPI: PhotoUploadAPI {
    var delay: Duration = .seconds(2.5)

    func registerPhoto(sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest) async throws
        -> PhotoRegistration
    {
        try await Task.sleep(for: delay)
        throw APIError.server(status: 409, code: "PHOTO_LIMIT_REACHED", message: "사진 한도")
    }

    func markUploaded(photoId: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

enum ScreenStateFixtures {
    /// 상태마다 따로 쓰는 사진 폴더(업로드 큐). 열 때마다 비운다.
    static func photoRoot(_ name: String) -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("screen-photos-\(name)")
        try? FileManager.default.removeItem(at: url)
        return url
    }

    /// 기기 업로드 큐에 사진 `count`장을 넣어 둔다. 앱 모델의 큐가 만들어질 때 폴더에서 읽는다.
    static func enqueuePhotos(root: URL, sessionId: String, count: Int, firstShotOrder: Int) async {
        let queue = UploadQueue(
            rootDirectory: root, userId: LibraryFixtures.userA, api: NoPhotoUploadAPI(),
            uploader: NoBackgroundUploader())
        let jpeg = await SessionScreenFixtures.pageImage()
        for offset in 0..<count {
            _ = try? await queue.enqueue(
                sessionId: sessionId, jpeg: jpeg, shotOrder: firstShotOrder + offset, blurScore: 0.9)
        }
        await queue.stop()
    }

    /// 되짚어 보기 응답. 사진마다 상태를 고른다.
    static func review(sessionId: String, _ statuses: [ReviewPhotoStatus]) -> SessionReview {
        let photos = statuses.enumerated().map { offset, status in
            photo("ph_\(offset + 1)", shotOrder: offset + 1, page: 132 + offset, status: status)
        }
        let ready = photos.filter { [.ready, .lowOcr, .failed].contains($0.status) }.count
        return SessionReview(
            sessionId: sessionId, status: "reviewing", photos: photos,
            progress: ReviewProgress(ready: ready, total: photos.count), pollAfterMs: nil)
    }

    private static func photo(_ photoId: String, shotOrder: Int, page: Int, status: ReviewPhotoStatus)
        -> ReviewPhoto
    {
        let sentences = SessionScreenFixtures.sentences
        guard status == .ready else {
            return ReviewPhoto(
                photoId: photoId, shotOrder: shotOrder, status: status,
                pageNumber: status == .lowOcr ? page : nil,
                sentenceCount: 0, otherSentenceCount: 0, marked: [], recommended: [])
        }
        let marked = shotOrder.isMultiple(of: 2) ? 1...1 : 3...4
        let markedText = sentences.filter { marked.contains($0.idx) }.map(\.text).joined(separator: " ")
        return ReviewPhoto(
            photoId: photoId, shotOrder: shotOrder, status: .ready, pageNumber: page,
            sentenceCount: sentences.count,
            otherSentenceCount: sentences.count - marked.count - 1,
            marked: [
                ReviewMarked(
                    start: marked.lowerBound, end: marked.upperBound, text: markedText, markType: "highlighter")
            ],
            recommended: [ReviewRecommended(start: 6, end: 6, text: sentences[5].text)]
        )
    }
}
