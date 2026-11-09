import APIClient
import Foundation
import Observation

/// 독서 중 화면(S05, `v2-Reading`) 화면 모델. 나가는 길은 "독서 끝"뿐이다(SES-03).
@MainActor
@Observable
final class ReadingModel {
    private(set) var session: ReadingSession?
    private(set) var bookTitle: String?
    /// "사진 N장". 서버 `photoCount` + 이 세션의 큐에서 아직 등록되지 않은 사진 수.
    private(set) var photoCountText: String?
    private(set) var isEnding = false
    private(set) var message: String?

    let sessionId: String
    private let sessionAPI: any SessionReadingAPI
    private let bookDetailAPI: any BookDetailAPI
    private let uploadQueue: UploadQueue?
    private let now: @MainActor () -> Date
    private let onRoute: @MainActor (SessionRoute) -> Void
    private let onNotFound: @MainActor () -> Void
    /// 처음 누른 "독서 끝" 시각. 다시 보낼 때도 이 값(SES-03).
    private var endedAt: Date?

    init(
        sessionId: String,
        sessionAPI: any SessionReadingAPI,
        bookDetailAPI: any BookDetailAPI,
        uploadQueue: UploadQueue?,
        now: @escaping @MainActor () -> Date = { Date() },
        onRoute: @escaping @MainActor (SessionRoute) -> Void,
        onNotFound: @escaping @MainActor () -> Void
    ) {
        self.sessionId = sessionId
        self.sessionAPI = sessionAPI
        self.bookDetailAPI = bookDetailAPI
        self.uploadQueue = uploadQueue
        self.now = now
        self.onRoute = onRoute
        self.onNotFound = onNotFound
    }

    /// 들어올 때. 열린 세션이 아니면 갈 곳으로 보낸다.
    func onAppear() async {
        let loaded: ReadingSession
        do {
            loaded = try await sessionAPI.session(id: sessionId)
        } catch APIError.server(status: 404, _, _) {
            onNotFound()
            return
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
            return
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
            return
        }
        switch loaded.status {
        case .reviewing:
            onRoute(.review(sessionId: sessionId))
            return
        case .done:
            await routeAfterEnd(status: .done)
            return
        case .open:
            break
        }
        message = nil
        session = loaded
        _ = await uploadQueue?.alignShotOrder(sessionId: sessionId, serverPhotoCount: loaded.photoCount)
        await recountPhotos()
        if bookTitle == nil {
            bookTitle = try? await bookDetailAPI.bookDetail(id: loaded.bookId).title
        }
    }

    /// 앞으로 옴. 타이머는 `elapsedText`가 부를 때마다 시각으로 센다.
    func sceneBecameActive() async {
        await recountPhotos()
    }

    /// 촬영 확정 뒤(단위 8).
    func photoAdded() async {
        await recountPhotos()
    }

    /// `startedAt`부터 지금까지. 1시간 미만 `mm:ss`, 넘으면 `h:mm:ss`.
    var elapsedText: String? {
        guard let session else { return nil }
        let seconds = max(0, Int(now().timeIntervalSince(session.startedAt)))
        let hours = seconds / 3600
        let minutes = seconds % 3600 / 60
        let rest = seconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, rest)
        }
        return String(format: "%02d:%02d", minutes, rest)
    }

    /// "독서 끝"과 "다시 해 보기".
    func endReading() async {
        guard !isEnding else { return }
        isEnding = true
        defer { isEnding = false }
        var endedAt = self.endedAt ?? now()
        if let uploadQueue {
            endedAt = await uploadQueue.firstEndedAt(sessionId: sessionId, proposed: endedAt)
        }
        self.endedAt = endedAt
        message = nil
        do {
            let ended = try await sessionAPI.endSession(id: sessionId, endedAt: endedAt)
            await routeAfterEnd(status: ended.status)
        } catch APIError.server(status: 404, _, _) {
            onNotFound()
        } catch APIError.network {
            message = "인터넷에 연결되어 있지 않아요"
        } catch {
            message = "잠시 뒤에 다시 해 주세요"
        }
    }

    /// 독서 끝 뒤 갈 곳. 서버 상태와 기기 큐를 함께 본다(spec Decisions).
    private func routeAfterEnd(status: SessionStatus) async {
        let pending = await uploadQueue?.pendingCount(sessionId: sessionId) ?? 0
        if status == .reviewing || pending > 0 {
            onRoute(.review(sessionId: sessionId))
        } else {
            onRoute(.summary(sessionId: sessionId))
        }
    }

    private func recountPhotos() async {
        guard let session else { return }
        let unregistered = await uploadQueue?.unregisteredCount(sessionId: sessionId) ?? 0
        photoCountText = "사진 \(session.photoCount + unregistered)장"
    }
}

extension ReadingModel: CustomStringConvertible {
    nonisolated var description: String { "ReadingModel" }
}
