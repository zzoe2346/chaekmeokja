import APIClient
import DesignSystem
import Foundation
import Observation

/// 서랍(책을 정하지 않고 찍어 둔 묶음). 홈의 쌓인 종이와 서랍 화면이 같이 본다. `AppModel`이 하나 갖는다.
@MainActor
@Observable
final class DrawerModel {
    /// 서랍 묶음, 최근 순.
    private(set) var items: [DrawerItem] = []
    /// 불러오는 중, 받음, 처음 받지 못함. 다른 목록 화면과 같이 받기 전에는 빈 서랍을 그리지 않는다.
    private(set) var phase: LoadPhase = .loading
    /// 서랍 화면.
    var isPresented = false
    /// 책을 고르는 묶음의 책 고르기 시트.
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    /// 버릴지 묻는 묶음.
    var discardTarget: DrawerItem?
    /// 버리기 실패 문구.
    private(set) var message: String?

    /// 서랍 안 사진 수 합. 서버가 목록 상한과 상관없이 모두 센다.
    private(set) var pageCount = 0

    private let api: any DrawerAPI
    private let cancelAPI: any SessionCancelAPI
    private let makeBookPicker:
        @MainActor (_ startAPI: any SessionStartAPI, _ onStarted: @escaping @MainActor (String) -> Void) ->
            BookPickerModel
    /// 책을 정한 묶음을 되짚어 보기로 연다. 서랍 화면이 다 닫힌 뒤 부른다.
    private let openReview: @MainActor (_ sessionId: String) -> Void
    /// 그 세션의 사진이 서버에 다 등록될 때까지 기다린다(업로드 큐). 서버는 등록된 사진만 센다.
    private let waitForRegistration: @MainActor (_ sessionId: String) async -> Void
    private var pickingSessionId: String?
    private var reviewAfterDismiss: String?
    private var loadGeneration = 0

    init(
        api: any DrawerAPI,
        cancelAPI: any SessionCancelAPI,
        makeBookPicker:
            @escaping @MainActor (any SessionStartAPI, @escaping @MainActor (String) -> Void) -> BookPickerModel,
        openReview: @escaping @MainActor (String) -> Void,
        waitForRegistration: @escaping @MainActor (String) async -> Void = { _ in }
    ) {
        self.waitForRegistration = waitForRegistration
        self.api = api
        self.cancelAPI = cancelAPI
        self.makeBookPicker = makeBookPicker
        self.openReview = openReview
    }

    // MARK: 불러오기

    func load() async {
        loadGeneration += 1
        let generation = loadGeneration
        do {
            let list = try await api.drawer()
            guard generation == loadGeneration else { return }
            DSMotion.perform {
                self.items = list.items
                self.pageCount = list.pageCount
            }
            phase = .loaded
        } catch {
            guard generation == loadGeneration else { return }
            if phase != .loaded { phase = .failed }
        }
    }

    /// 스캔에서 "나중에 고르기"로 묶음을 넣은 직후. 바로 한 번 받고, 사진이 다 등록되면 한 번 더 받는다.
    func didDefer(sessionId: String) async {
        await load()
        await waitForRegistration(sessionId)
        await load()
    }

    /// 로그아웃.
    func clear() {
        items = []
        pageCount = 0
        phase = .loading
        isPresented = false
        bookPicker = nil
    }

    // MARK: 서랍 화면

    func open() {
        message = nil
        isPresented = true
        Task { await load() }
    }

    /// 서랍 화면이 다 닫혔을 때. 책을 정한 묶음이 있으면 되짚어 보기를 띄운다.
    func didDismiss() {
        guard let sessionId = reviewAfterDismiss else { return }
        reviewAfterDismiss = nil
        openReview(sessionId)
    }

    // MARK: 책 정하기

    func pickBook(for item: DrawerItem) {
        pickingSessionId = item.sessionId
        let startAPI = SetBookStartAPI(api: api, sessionId: item.sessionId) { [weak self] id in
            self?.remove(sessionId: id)
        }
        bookPicker = makeBookPicker(startAPI) { [weak self] id in
            self?.bookSet(sessionId: id)
        }
        isBookPickerPresented = true
    }

    private func bookSet(sessionId: String) {
        remove(sessionId: sessionId)
        reviewAfterDismiss = sessionId
        isBookPickerPresented = false
    }

    /// 책 고르기 시트가 다 닫혔을 때. 책을 정했으면 서랍 화면도 닫는다(다 닫힌 뒤 되짚어 보기).
    func bookPickerDidDismiss() {
        bookPicker = nil
        pickingSessionId = nil
        if reviewAfterDismiss != nil { isPresented = false }
    }

    // MARK: 버리기

    func askDiscard(_ item: DrawerItem) {
        DSMotion.perform { message = nil }
        discardTarget = item
    }

    /// "버리기": 묶음과 사진을 지운다(`POST /sessions/{id}/cancel`). 목록에서 먼저 빼고, 실패하면 되돌린다.
    /// 알림창이 닫히며 `discardTarget`이 먼저 비므로 버릴 묶음은 부르는 쪽이 넘긴다.
    func discard(_ item: DrawerItem) async {
        discardTarget = nil
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        // 버리기 전에 떠난 목록 응답이 늦게 와서 뺀 묶음을 되살리지 않게 한다.
        loadGeneration += 1
        DSMotion.perform { remove(sessionId: item.sessionId) }
        do {
            try await cancelAPI.cancelSession(id: item.sessionId)
            finishDiscard(item)
        } catch APIError.server(status: 404, _, _) {
            finishDiscard(item)
        } catch {
            // 묶음이 제자리로 돌아오고 실패 줄이 흐려지며 들어온다.
            DSMotion.perform {
                restore(item, at: index)
                message = ErrorText.message(for: error)
            }
        }
    }

    /// 서버에서 지워졌다. 지우는 동안 받은 목록에 묶음이 남아 있으면 마저 뺀다.
    private func finishDiscard(_ item: DrawerItem) {
        loadGeneration += 1
        guard items.contains(where: { $0.id == item.id }) else { return }
        DSMotion.perform { remove(sessionId: item.sessionId) }
    }

    /// 버리지 못한 묶음을 있던 자리로 되돌린다. 그사이 목록을 다시 받아 이미 있으면 그대로 둔다.
    private func restore(_ item: DrawerItem, at index: Int) {
        guard !items.contains(where: { $0.id == item.id }) else { return }
        items.insert(item, at: min(index, items.count))
        pageCount += item.photoCount
    }

    /// 목록에서 묶음을 빼고 쪽 수도 그만큼 줄인다.
    private func remove(sessionId: String) {
        guard let index = items.firstIndex(where: { $0.sessionId == sessionId }) else { return }
        pageCount = max(0, pageCount - items[index].photoCount)
        items.remove(at: index)
    }
}

/// 책 고르기 시트의 "책을 누르면 시작"을 "이 묶음에 책 정하기"로 바꾼다.
private struct SetBookStartAPI: SessionStartAPI {
    let api: any DrawerAPI
    let sessionId: String
    /// 묶음이 더는 서랍에 없다(다른 기기에서 책을 정함, 버림). 목록에서 뺀다. 실패 문구는 시트가 보인다.
    let onGone: @MainActor (String) -> Void

    func startSession(bookId: String) async throws -> ReadingSession {
        do {
            return try await api.setSessionBook(sessionId: sessionId, bookId: bookId)
        } catch {
            if Self.isGone(error) { await onGone(sessionId) }
            throw error
        }
    }

    private static func isGone(_ error: any Error) -> Bool {
        switch ServerErrorCode(error) {
        case .notFound, .sessionBookAlreadySet, .sessionClosed: true
        default: false
        }
    }
}

/// 서랍 API가 없는 자리(미리 보기, 서랍을 보지 않는 테스트).
struct NoDrawerAPI: DrawerAPI {
    func startDrawerSession() async throws -> ReadingSession { throw APIError.unexpected(status: 0) }
    func startScanSession(bookId: String) async throws -> ReadingSession { throw APIError.unexpected(status: 0) }
    func drawer() async throws -> DrawerList { DrawerList(items: [], pageCount: 0) }
    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        throw APIError.unexpected(status: 0)
    }
}
