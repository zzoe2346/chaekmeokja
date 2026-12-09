import APIClient
import Foundation
import Observation

/// 스캔(탭 바 오른쪽 버튼) 화면 모델. 책을 묻지 않고 카메라부터 띄우고, "완료" 뒤 책 고르기 시트를 한 번 연다.
///
/// 찍는 동안 사진은 기기 메모리에만 둔다. 책을 고르면 그 책으로 세션을 만들고(`POST /sessions`),
/// 찍은 사진을 업로드 큐에 넣고, 바로 독서를 끝내(`POST /sessions/{id}/end`) 되짚어 보기로 간다.
/// 스캔 세션은 독서 시간을 재지 않는다. 결산은 시간 칸 없이 그린다.
@MainActor
@Observable
final class ScanModel {
    /// 지금 떠 있는 촬영. 책 고르기 시트가 뜨면 nil.
    private(set) var capture: CaptureModel?
    /// "완료" 뒤 책 고르기 시트.
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    /// 책을 고르지 않고 시트를 닫았을 때의 "찍은 사진 N장을 버릴까요?".
    var showsDiscardConfirm = false
    /// 세션을 만들고 사진을 넣는 중.
    private(set) var isSaving = false
    /// 서랍 묶음 만들기나 독서 끝이 실패한 문구. "다시 해 보기"로 이어서 한다.
    private(set) var message: String?

    /// 찍어서 확정한 사진, 찍은 순서.
    private(set) var photos: [ProcessedPhoto] = []
    /// 책을 골라 만든 세션. 시트가 다 닫힌 뒤 끝낸다.
    private var startedSessionId: String?

    private let makeCapture: @MainActor (ScanModel) -> CaptureModel
    private let makeBookPicker: @MainActor (ScanModel) -> BookPickerModel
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
    /// "나중에 고르기"를 눌렀다. 시트가 다 닫힌 뒤 책 없는 세션(서랍 묶음)을 만든다.
    private var defersToDrawer = false
    /// 만든 세션이 서랍 묶음인지.
    private var isDrawerSession = false

    init(
        makeCapture: @escaping @MainActor (ScanModel) -> CaptureModel,
        makeBookPicker: @escaping @MainActor (ScanModel) -> BookPickerModel,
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

    var discardMessage: String { String(localized: .scanDiscardMessage(photos.count)) }

    // MARK: 촬영

    /// 촬영이 확정한 사진 한 장.
    func add(_ photo: ProcessedPhoto) {
        photos.append(photo)
    }

    /// 촬영의 "완료"·닫기. 찍은 것이 없으면 스캔을 닫고, 있으면 책 고르기 시트를 연다.
    func captureClosed() {
        capture = nil
        guard !photos.isEmpty else {
            onCancel()
            return
        }
        openBookPicker()
    }

    private func openBookPicker() {
        bookPicker = makeBookPicker(self)
        isBookPickerPresented = true
    }

    // MARK: 책 고르기

    /// 책 고르기의 시작(201) 또는 이미 열린 세션(409). 시트를 닫고, 다 닫힌 뒤 사진을 넣는다.
    func sessionStarted(id: String) {
        startedSessionId = id
        isBookPickerPresented = false
    }

    /// "나중에 고르기": 시트를 닫고, 다 닫힌 뒤 서랍에 넣는다.
    func deferToDrawer() {
        defersToDrawer = true
        isBookPickerPresented = false
    }

    /// 책 고르기 시트가 다 닫혔을 때. 책을 골랐거나 서랍을 골랐으면 이어서 넣고, 아니면 버릴지 묻는다.
    func bookPickerDidDismiss() async {
        bookPicker = nil
        if startedSessionId != nil || defersToDrawer {
            await finish()
        } else {
            showsDiscardConfirm = true
        }
    }

    /// "책 고르기": 시트를 다시 연다.
    func keepPhotos() {
        showsDiscardConfirm = false
        openBookPicker()
    }

    /// "버리기": 찍은 사진을 버리고 스캔을 닫는다.
    func discard() {
        showsDiscardConfirm = false
        photos = []
        onCancel()
    }

    // MARK: 넣고 끝내기

    /// 사진을 큐에 넣고 독서를 끝낸 뒤 되짚어 보기로. 한 번 넣은 사진은 다시 넣지 않는다.
    func finish() async {
        guard !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        message = nil
        if startedSessionId == nil, defersToDrawer {
            do {
                startedSessionId = try await drawerAPI.startDrawerSession().id
                isDrawerSession = true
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
        if isDrawerSession {
            onDeferred(sessionId)
        } else {
            onFinished(sessionId)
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
