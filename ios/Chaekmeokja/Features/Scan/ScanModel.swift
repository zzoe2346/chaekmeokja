import APIClient
import Foundation
import Observation

/// 스캔(탭 바 오른쪽 버튼) 화면 모델. 책을 묻지 않고 카메라부터 띄우고, 셔터 위 띠에서 넣을 곳을 고른다.
///
/// 넣을 곳은 서랍(기본)이나 책 한 권이다. "완료" 때 정해진 곳으로 찍은 사진을 모두 넣는다.
/// 찍는 동안 사진은 기기 메모리에만 둔다. 책이면 그 책으로 세션을 만들고(`POST /sessions`, 스캔),
/// 서랍이면 책 없는 세션(서랍 묶음)을 만든다. 사진을 업로드 큐에 넣고 바로 독서를 끝낸다(`POST /sessions/{id}/end`).
/// 스캔 세션은 독서 시간을 재지 않는다. 결산은 시간 칸 없이 그린다.
@MainActor
@Observable
final class ScanModel {
    /// 넣을 곳.
    enum Target: Equatable {
        /// 서랍(나중에 고르기).
        case drawer
        case book(id: String)
    }

    /// 지금 떠 있는 촬영. "완료" 뒤 넣는 동안 nil.
    private(set) var capture: CaptureModel?
    /// 띠에서 고른 넣을 곳. 카메라가 열리면 서랍.
    private(set) var target: Target = .drawer
    /// 띠의 책, 왼쪽부터. 최근 읽는 책 최대 3권에 [다른 책]으로 고른 책이 앞에 들어온다.
    private(set) var stripBooks: [Book] = []
    /// [다른 책]의 책 고르기 시트.
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    /// 세션을 만들고 사진을 넣는 중.
    private(set) var isSaving = false
    /// 세션 만들기나 독서 끝이 실패한 문구. "다시 해 보기"로 이어서 한다.
    private(set) var message: String?

    /// 찍어서 확정한 사진, 찍은 순서.
    private(set) var photos: [ProcessedPhoto] = []
    /// 넣을 곳으로 만든 세션.
    private var startedSessionId: String?
    /// "완료" 때 정해진 넣을 곳. 실패 뒤 다시 해도 같은 곳에 넣는다.
    private var finalTarget: Target?
    /// "완료" 뒤 넣기. 테스트가 끝나기를 기다린다.
    @ObservationIgnored private(set) var finishTask: Task<Void, Never>?

    /// 띠에 보일 책 수의 상한. 화면 너비(서랍, 책, 다른 책 다섯 칸)로 정한 값이다.
    static let stripBookLimit = 3

    private let makeCapture: @MainActor (ScanModel) -> CaptureModel
    private let makeBookPicker: @MainActor (ScanModel) -> BookPickerModel
    private let loadRecentBooks: @MainActor (_ limit: Int) async -> [Book]
    private let book: @MainActor (_ id: String) -> Book?
    private let sessionAPI: any SessionReadingAPI
    private let uploadQueue: UploadQueue?
    private let config: @MainActor () -> AppConfig?
    private let triggerUploads: @MainActor () -> Void
    private let now: @MainActor () -> Date
    private let onCancel: @MainActor () -> Void
    private let onFinished: @MainActor (_ sessionId: String) -> Void
    private let drawerAPI: any DrawerAPI
    /// 서랍 묶음을 다 넣고 끝냈다. 그 세션 ID.
    private let onDeferred: @MainActor (_ sessionId: String) -> Void
    /// [다른 책] 시트에서 고른 책. 시트가 다 닫힌 뒤 띠에 넣는다.
    private var pickedBookId: String?

    /// - Parameters:
    ///   - makeBookPicker: [다른 책] 시트. 책을 고르면 `bookPicked(id:)`를 불러야 한다(세션은 만들지 않는다).
    ///   - loadRecentBooks: 최근 읽는 책, 최근 순으로 최대 `limit`권. 못 받으면 빈 목록.
    ///   - book: 받은 적 있는 책 하나. [다른 책]에서 고른 책을 띠에 그린다.
    init(
        makeCapture: @escaping @MainActor (ScanModel) -> CaptureModel,
        makeBookPicker: @escaping @MainActor (ScanModel) -> BookPickerModel,
        loadRecentBooks: @escaping @MainActor (_ limit: Int) async -> [Book] = { _ in [] },
        book: @escaping @MainActor (_ id: String) -> Book? = { _ in nil },
        sessionAPI: any SessionReadingAPI,
        uploadQueue: UploadQueue?,
        config: @escaping @MainActor () -> AppConfig?,
        triggerUploads: @escaping @MainActor () -> Void,
        now: @escaping @MainActor () -> Date = { Date() },
        onCancel: @escaping @MainActor () -> Void,
        onFinished: @escaping @MainActor (_ sessionId: String) -> Void,
        drawerAPI: any DrawerAPI = NoDrawerAPI(),
        onDeferred: @escaping @MainActor (String) -> Void = { _ in }
    ) {
        self.drawerAPI = drawerAPI
        self.onDeferred = onDeferred
        self.makeCapture = makeCapture
        self.makeBookPicker = makeBookPicker
        self.loadRecentBooks = loadRecentBooks
        self.book = book
        self.sessionAPI = sessionAPI
        self.uploadQueue = uploadQueue
        self.config = config
        self.triggerUploads = triggerUploads
        self.now = now
        self.onCancel = onCancel
        self.onFinished = onFinished
        capture = makeCapture(self)
    }

    var photoCount: Int { photos.count }

    // MARK: 넣을 곳 띠

    /// 띠의 최근 책을 받는다. 이미 받았으면 다시 받지 않는다.
    func loadStrip() async {
        guard stripBooks.isEmpty else { return }
        let recent = await loadRecentBooks(Self.stripBookLimit)
        // 받는 동안 [다른 책]으로 고른 책이 있으면 그 책을 앞에 둔다.
        stripBooks = Self.merge(front: stripBooks, recent)
    }

    /// 위 띠 가운데 제목. "서랍에 넣기" 또는 "<책 제목>에 넣기".
    var targetTitle: String {
        switch target {
        case .drawer:
            String(localized: .scanTargetDrawerTitle)
        case .book(let id):
            String(localized: .scanTargetBookTitle(bookTitle(id: id)))
        }
    }

    /// 띠에서 서랍이나 책을 고른다.
    func select(_ target: Target) {
        self.target = target
    }

    /// [다른 책]: 책 고르기 시트를 연다.
    func openOtherBook() {
        bookPicker = makeBookPicker(self)
        isBookPickerPresented = true
    }

    /// [다른 책] 시트에서 책을 골랐다. 시트를 닫고, 다 닫힌 뒤 띠에 넣어 고른다.
    func bookPicked(id: String) {
        pickedBookId = id
        isBookPickerPresented = false
    }

    /// [다른 책] 시트가 다 닫혔을 때. 고른 책이 있으면 띠 앞에 넣고 고른다. 없으면 그대로.
    func bookPickerDidDismiss() async {
        bookPicker = nil
        guard let id = pickedBookId else { return }
        pickedBookId = nil
        if !stripBooks.contains(where: { $0.id == id }) {
            var picked = book(id)
            if picked == nil {
                // 시트에서 새로 넣은 책은 아직 받은 적이 없다. 최근 책을 다시 받아 찾는다.
                picked = await loadRecentBooks(Self.stripBookLimit).first { $0.id == id }
            }
            guard let picked else { return }
            stripBooks = Self.merge(front: [picked], stripBooks)
        }
        target = .book(id: id)
    }

    private func bookTitle(id: String) -> String {
        stripBooks.first { $0.id == id }?.title ?? book(id)?.title ?? ""
    }

    /// 앞 책을 먼저, 겹치는 책은 한 번만, 상한까지.
    private static func merge(front: [Book], _ rest: [Book]) -> [Book] {
        var seen = Set<String>()
        return (front + rest).filter { seen.insert($0.id).inserted }.prefix(stripBookLimit).map { $0 }
    }

    // MARK: 촬영

    /// 촬영이 확정한 사진 한 장.
    func add(_ photo: ProcessedPhoto) {
        photos.append(photo)
    }

    /// 촬영의 "완료"·닫기. 찍은 것이 없으면 스캔을 닫고, 있으면 고른 곳에 넣는다.
    func captureClosed() {
        capture = nil
        isBookPickerPresented = false
        guard !photos.isEmpty else {
            onCancel()
            return
        }
        finalTarget = target
        finishTask = Task { await finish() }
    }

    // MARK: 넣고 끝내기

    /// 고른 곳으로 세션을 만들고, 사진을 큐에 넣고, 독서를 끝낸다. 책이면 되짚어 보기로, 서랍이면 닫는다.
    /// 한 번 넣은 사진은 다시 넣지 않는다.
    func finish() async {
        guard !isSaving, let finalTarget else { return }
        isSaving = true
        defer { isSaving = false }
        message = nil
        if startedSessionId == nil {
            do {
                switch finalTarget {
                case .drawer:
                    startedSessionId = try await drawerAPI.startDrawerSession().id
                case .book(let id):
                    startedSessionId = try await ScanStartAPI(api: drawerAPI).startSession(bookId: id).id
                }
            } catch SessionStartError.alreadyOpen(let sessionId) {
                startedSessionId = sessionId
            } catch {
                message = ErrorText.message(for: error)
                return
            }
        }
        guard let sessionId = startedSessionId else { return }
        if let uploadQueue, !photos.isEmpty {
            let toQueue = photos
            for photo in toQueue {
                let order = await uploadQueue.takeShotOrder(sessionId: sessionId)
                do {
                    _ = try await uploadQueue.enqueue(
                        sessionId: sessionId, jpeg: photo.jpeg, shotOrder: order, blurScore: photo.blurScore,
                        clientOcrLimits: config()?.clientOcrLimits)
                    photos.removeFirst()
                } catch {
                    message = String(localized: .captureFailedSave)
                    return
                }
            }
            triggerUploads()
        }
        let endedAt = await uploadQueue?.firstEndedAt(sessionId: sessionId, proposed: now()) ?? now()
        do {
            _ = try await sessionAPI.endSession(id: sessionId, endedAt: endedAt)
        } catch {
            message = ErrorText.message(for: error)
            return
        }
        switch finalTarget {
        case .drawer: onDeferred(sessionId)
        case .book: onFinished(sessionId)
        }
    }
}

/// 스캔에서 고른 책으로 세션을 만든다. 서버가 스캔으로 적어 통계와 읽은 시간에서 뺀다.
struct ScanStartAPI: SessionStartAPI {
    let api: any DrawerAPI

    func startSession(bookId: String) async throws -> ReadingSession {
        try await api.startScanSession(bookId: bookId)
    }
}

extension ScanModel: Identifiable {
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }
}
