import APIClient
import DesignSystem
import Foundation
import Synchronization
import UIKit

/// `-screen X -state Y`(`ScreenState`)가 쓰는 가짜. 정해 둔 값만 돌려준다.

/// `POST /books`. 늘 같은 책이 있다고 답한다(409 `BOOK_DUPLICATE`, `details.bookId`).
struct ScreenDuplicateBookAddAPI: BookAddAPI {
    func addBook(title: String, author: String?) async throws -> Book {
        throw BookAddError.duplicate(existingBookId: "bk_1")
    }
}

/// 사진 등록. `release()` 전까지 응답을 미루고, 그 뒤 409 `PHOTO_LIMIT_REACHED`로 답한다.
/// 독서 중 화면이 큐를 듣기 시작한 뒤에 응답이 가게 한다.
final class ScreenPhotoLimitUploadAPI: PhotoUploadAPI, Sendable {
    private let gate = ScreenGate()

    func release() {
        gate.open()
    }

    func registerPhoto(sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest) async throws
        -> PhotoRegistration
    {
        await gate.wait()
        throw APIError.server(status: 409, code: "PHOTO_LIMIT_REACHED", message: "사진 한도")
    }

    func markUploaded(photoId: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

/// 한 번 열리면 기다리던 쪽과 이후에 오는 쪽을 모두 보낸다.
final class ScreenGate: Sendable {
    private struct State {
        var isOpen = false
        var waiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func open() {
        let waiters = state.withLock { state in
            state.isOpen = true
            defer { state.waiters = [] }
            return state.waiters
        }
        for waiter in waiters { waiter.resume() }
    }

    func wait() async {
        await withCheckedContinuation { continuation in
            let isOpen = state.withLock { state in
                if state.isOpen { return true }
                state.waiters.append(continuation)
                return false
            }
            if isOpen { continuation.resume() }
        }
    }
}

/// 잠들면 취소될 때까지 깨지 않는 시계. 해보기 "실행 취소" 띠를 저절로 숨기지 않아 스크린샷에 남는다.
struct ScreenHeldClock: Clock {
    typealias Instant = ContinuousClock.Instant

    var now: Instant { ContinuousClock.now }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        while true {
            try await Task.sleep(for: .seconds(3600))
        }
    }
}

enum ScreenStateFixtures {
    /// 문장 상세·오늘의 문장이 받는 문장(SEO-233). `withFeeling`은 감상과 해보기 둘, `editing`은 사진 있는 132쪽 문장,
    /// 그 밖은 사진 없는 문장.
    static func highlightDetail(_ state: ScreenState) -> HighlightDetail {
        switch state {
        case .withFeeling:
            var detail = HighlightDetailFixtures.detail(
                photoId: nil,
                actions: [
                    HighlightAction(id: "act_1", content: "회의에서 질문 하나 먼저 하기", status: "todo"),
                    HighlightAction(id: "act_2", content: "하루 10분 쓰기", status: "done"),
                ])
            detail.feeling = HighlightFeeling(
                rating: 4, emotions: [.comfort, .resolve], memo: "회의 전에 다시 읽을 것",
                updatedAt: HighlightDetailFixtures.defaultSavedAt)
            return detail
        case .editing:
            return HighlightDetailFixtures.detail(page: 132, photoId: "ph_1")
        default:
            return HighlightDetailFixtures.detail(photoId: nil)
        }
    }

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

    /// `.morePending` 서재: 이어서 하기 3개 중 맨 아래가 사진을 다 본 되짚어 보기(마치기만 남음), 다 읽은 책 4권.
    static var morePendingLibrary: Library {
        let finishOnly = Library.Pending(
            sessionId: "ses_1", kind: .review, bookTitle: "데미안", endedAt: LibraryFixtures.olderReview.endedAt,
            remainingPhotoCount: 0, suggestionCount: nil)
        return LibraryFixtures.full(pending: [LibraryFixtures.review, LibraryFixtures.action, finishOnly])
    }

    /// 해볼 것 첫 쪽에서 `removed`를 뺀 것. 지운 뒤 다시 불러오면 서버가 돌려줄 값.
    static func page(_ todos: [Action], removing removed: String, done: Int) -> ActionPage {
        let rest = todos.filter { $0.id != removed }
        return ActionListFixtures.page(rest, todo: rest.count, done: done)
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

/// `-state recommendButton`·`recommendButtonAuto`: AI 추천을 버튼으로 받는 가짜 서버. 사진 둘 다 추천을 받기 전(`none`).
/// 받기를 누르면 고르는 중(`pending`)이고, 누른 지 `delay` 뒤 추천 둘(6번, 8번)이 온다. 고르는 동안 다시 받기 간격을 준다.
/// `autoAfter`가 있으면 처음 받은 때부터 그만큼 뒤에 첫 사진을 스스로 누른 것처럼 한다(녹화용, 누르지 않아도 흐름이 보인다).
final class ScreenRecommendServer: ReviewAPI, ReviewRecommendAPI, ReviewSentencesAPI, Sendable {
    private struct State {
        var openedAt: Date?
        var requestedAt: [String: Date] = [:]
    }

    static let recommendedIdx = [6, 8]
    private static let pollAfterMs = 500

    private let state = Mutex(State())
    private let delay: TimeInterval
    private let autoAfter: TimeInterval?
    private let now: @Sendable () -> Date

    init(delay: TimeInterval = 2, autoAfter: TimeInterval? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.delay = delay
        self.autoAfter = autoAfter
        self.now = now
    }

    func review(sessionId: String, ifNoneMatch: String?) async throws -> ReviewFetch {
        let time = now()
        let requested = state.withLock { state in
            let opened = state.openedAt ?? time
            state.openedAt = opened
            if let autoAfter, state.requestedAt["ph_1"] == nil, time.timeIntervalSince(opened) >= autoAfter {
                state.requestedAt["ph_1"] = opened.addingTimeInterval(autoAfter)
            }
            return state.requestedAt
        }
        let pages: [(id: String, page: Int, marked: ClosedRange<Int>)] = [
            ("ph_1", 132, 3...4), ("ph_2", 133, 1...1),
        ]
        let photos = pages.enumerated().map { offset, photo in
            Self.photo(
                photo.id, shotOrder: offset + 1, page: photo.page, marked: photo.marked,
                recommendation: recommendation(requestedAt: requested[photo.id], time: time))
        }
        // 고르는 중이거나 스스로 누를 때를 기다리는 동안 다시 받게 한다.
        let waiting = autoAfter != nil && requested["ph_1"] == nil
        let pending = photos.contains { $0.recommendation == .pending }
        let review = SessionReview(
            sessionId: sessionId, status: "reviewing", photos: photos,
            progress: ReviewProgress(ready: photos.count, total: photos.count),
            pollAfterMs: pending || waiting ? Self.pollAfterMs : nil)
        return .fresh(review, etag: nil)
    }

    func requestRecommendation(sessionId: String, photoId: String) async throws -> ReviewRecommendation {
        let time = now()
        let requestedAt = state.withLock { state in
            let at = state.requestedAt[photoId] ?? time
            state.requestedAt[photoId] = at
            return at
        }
        return recommendation(requestedAt: requestedAt, time: time)
    }

    func sentences(photoId: String) async throws -> [ReviewSentence] {
        let requestedAt = state.withLock { $0.requestedAt[photoId] }
        let done = recommendation(requestedAt: requestedAt, time: now()) == .done
        let marked = photoId == "ph_2" ? 1...1 : 3...4
        return SessionScreenFixtures.sentences.map {
            ReviewSentence(
                idx: $0.idx, text: $0.text, marked: marked.contains($0.idx),
                recommended: done && Self.recommendedIdx.contains($0.idx))
        }
    }

    private func recommendation(requestedAt: Date?, time: Date) -> ReviewRecommendation {
        guard let requestedAt else { return .none }
        return time.timeIntervalSince(requestedAt) >= delay ? .done : .pending
    }

    private static func photo(
        _ photoId: String, shotOrder: Int, page: Int, marked: ClosedRange<Int>, recommendation: ReviewRecommendation
    ) -> ReviewPhoto {
        let sentences = SessionScreenFixtures.sentences
        let markedText = sentences.filter { marked.contains($0.idx) }.map(\.text).joined(separator: " ")
        let recommended =
            recommendation == .done
            ? recommendedIdx.map { ReviewRecommended(start: $0, end: $0, text: sentences[$0 - 1].text) } : []
        return ReviewPhoto(
            photoId: photoId, shotOrder: shotOrder, status: .ready, pageNumber: page,
            sentenceCount: sentences.count,
            otherSentenceCount: sentences.count - marked.count - recommended.count,
            marked: [
                ReviewMarked(
                    start: marked.lowerBound, end: marked.upperBound, text: markedText, markType: "highlighter")
            ],
            recommended: recommended,
            recommendation: recommendation)
    }
}

/// `-state deleteFailed`·`cancelFailed`·`failed`의 실패 응답(SEO-230). 부르면 늘 500을 던진다.
enum ScreenFailure {
    static let server = APIError.server(status: 500, code: "INTERNAL", message: "fake-server-error")
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "fake-not-found")
}

/// 책 고치기·지우기가 500.
struct ScreenFailingBookEditAPI: BookEditAPI {
    func updateBook(id: String, title: String?, author: BookAuthorChange, status: BookStatus?) async throws
        -> BookDetail
    {
        throw ScreenFailure.server
    }

    func deleteBook(id: String) async throws {
        throw ScreenFailure.server
    }
}

/// 문장 고치기·지우기가 500.
struct ScreenFailingHighlightEditAPI: HighlightEditAPI {
    func edit(id: String, text: String, method: HighlightEditMethod) async throws -> HighlightDetail {
        throw ScreenFailure.server
    }

    func aiCorrection(id: String) async throws -> AICorrection {
        throw ScreenFailure.server
    }

    func delete(id: String) async throws {
        throw ScreenFailure.server
    }
}

/// `POST /sessions/{id}/cancel`이 500.
struct ScreenFailingSessionCancelAPI: SessionCancelAPI {
    func cancelSession(id: String) async throws {
        throw ScreenFailure.server
    }
}

/// 계정 지우기가 500.
struct ScreenFailingAccountDeleteAPI: AccountDeleteAPI {
    func deleteAccount(reason: DeletionReason?) async throws {
        throw ScreenFailure.server
    }

    func discardTokens() {}
}

/// `GET /books`가 연결 실패(책 고르기 불러오기 실패).
struct ScreenFailingBooksAPI: BooksAPI {
    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        throw APIError.network(.notConnectedToInternet)
    }
}

// MARK: 세션 화면 불러오는 중(SEO-232)

/// 취소될 때까지 끝나지 않는다. 불러오는 중 상태를 화면에 붙잡아 둔다.
enum ScreenHold {
    static func forever() async throws -> Never {
        while true {
            try await Task.sleep(for: .seconds(3600))
        }
    }
}

/// `GET /sessions/{id}`가 끝나지 않는다(독서 중 "--:--", 표지 자리).
struct ScreenHeldSessionReadingAPI: SessionReadingAPI {
    func session(id: String) async throws -> ReadingSession {
        try await ScreenHold.forever()
    }

    func endSession(id: String, endedAt: Date) async throws -> ReadingSession {
        try await ScreenHold.forever()
    }
}

/// 해보기 제안이 끝나지 않는다(만드는 중 자리 카드).
struct ScreenHeldActionSuggestionAPI: ActionSuggestionAPI {
    func suggestions(sessionId: String) async throws -> ActionSuggestions {
        try await ScreenHold.forever()
    }

    func regenerate(sessionId: String, keepIds: [String]) async throws -> ActionSuggestions {
        try await ScreenHold.forever()
    }

    func finish(sessionId: String, accept: [ActionAccept], idempotencyKey: String) async throws
        -> [SessionSummaryAction]
    {
        try await ScreenHold.forever()
    }
}

/// 카메라 권한 확인이 끝나지 않는다(찍기 준비 중: 닫기와 꺼진 셔터).
struct ScreenHeldCameraAccess: CameraAccess {
    func authorization() async -> CameraAuthorization {
        try? await ScreenHold.forever()
        return .notDetermined
    }

    func requestAccess() async -> Bool {
        try? await ScreenHold.forever()
        return false
    }
}

/// 처리 중 상태(SEO-231)의 가짜. 응답을 끝내지 않아 돌림표가 보인 채로 스크린샷을 찍는다.
enum ScreenHeld {
    /// 취소될 때까지 기다린다.
    static func wait() async {
        try? await Task.sleep(for: .seconds(3600))
    }
}

/// `GET /books`. 첫 쪽은 다음 쪽이 있다고 답하고, 다음 쪽은 끝내지 않는다(끝 줄 돌림표).
struct ScreenLoadingMoreBooksAPI: BooksAPI {
    let reading: BookPage
    let finished: BookPage

    func books(status: BookStatus, cursor: String?, limit: Int?) async throws -> BookPage {
        guard cursor == nil else {
            await ScreenHeld.wait()
            throw CancellationError()
        }
        let page = status == .finished ? finished : reading
        return BookPage(items: page.items, nextCursor: "c_more")
    }
}

/// `POST /sessions`. 끝내지 않는다(책 고르기의 누른 줄 돌림표).
struct ScreenHeldSessionStartAPI: SessionStartAPI {
    func startSession(bookId: String) async throws -> ReadingSession {
        await ScreenHeld.wait()
        throw CancellationError()
    }
}

/// `POST /books`. 끝내지 않는다(책 추가 주 버튼 돌림표).
struct ScreenHeldBookAddAPI: BookAddAPI {
    func addBook(title: String, author: String?) async throws -> Book {
        await ScreenHeld.wait()
        throw CancellationError()
    }
}

/// `DELETE /me`. 끝내지 않는다(계정 지우기 "계속" 돌림표).
struct ScreenHeldAccountDeleteAPI: AccountDeleteAPI {
    func deleteAccount(reason: DeletionReason?) async throws {
        await ScreenHeld.wait()
        throw CancellationError()
    }

    func discardTokens() {}
}

/// `GET /actions`의 다음 쪽(커서 있음)만 끝내지 않는다(해보기 탭 끝 줄 돌림표). 나머지는 `base`에 맡긴다.
struct ScreenLoadingMoreActionsAPI: ActionsAPI {
    let base: any ActionsAPI

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        guard cursor == nil else {
            await ScreenHeld.wait()
            throw CancellationError()
        }
        return try await base.list(status: status, bookId: bookId, cursor: cursor, limit: limit)
    }

    func actionDetail(id: String) async throws -> Action {
        try await base.actionDetail(id: id)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        try await base.update(id: id, content: content, status: status)
    }

    func deleteAction(id: String) async throws {
        try await base.deleteAction(id: id)
    }

    func restoreAction(id: String) async throws -> Action {
        try await base.restoreAction(id: id)
    }
}

// MARK: - 표지 그림(`coverPicture`)

extension ScreenStateFixtures {
    /// 가짜 표지 그림 주소. 받지 않는다(`preloadCoverPicture()`가 그림을 미리 넣는다).
    static let coverPictureURL = URL(string: "https://example.invalid/covers/bk_1.jpg")!

    /// `coverPicture` 상태면 책에 표지 그림 주소를 붙인다. 다른 상태는 그대로.
    static func withCoverPicture(_ book: BookDetail, _ state: ScreenState) -> BookDetail {
        guard state == .coverPicture else { return book }
        var pictured = book
        pictured.coverUrl = coverPictureURL
        return pictured
    }

    /// 표지 그림을 그려 `CoverImageStore`에 넣는다. 화면이 그림을 받지 않고 바로 그린다.
    static func preloadCoverPicture() {
        CoverImageStore.preload(coverPicture, for: coverPictureURL)
    }

    /// 책 표지처럼 보이는 그림 하나(남색 면, 해, 흰 제목).
    static var coverPicture: UIImage {
        let size = CGSize(width: 320, height: 460)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor(red: 0.12, green: 0.18, blue: 0.32, alpha: 1).setFill()
            context.fill(CGRect(origin: .zero, size: size))
            UIColor(red: 0.96, green: 0.62, blue: 0.26, alpha: 1).setFill()
            context.cgContext.fillEllipse(in: CGRect(x: 90, y: 230, width: 140, height: 140))
            let title = NSAttributedString(
                string: "아주 작은\n습관의 힘",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 40, weight: .heavy),
                    .foregroundColor: UIColor.white,
                ])
            title.draw(in: CGRect(x: 28, y: 40, width: 264, height: 120))
            let author = NSAttributedString(
                string: "제임스 클리어",
                attributes: [
                    .font: UIFont.systemFont(ofSize: 20, weight: .medium),
                    .foregroundColor: UIColor(white: 1, alpha: 0.8),
                ])
            author.draw(at: CGPoint(x: 28, y: 400))
        }
    }
}
