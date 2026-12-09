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
    /// 서랍 화면 목록을 처음 받지 못했다.
    private(set) var loadFailed = false
    /// 서랍 화면.
    var isPresented = false
    /// 책을 고르는 묶음의 책 고르기 시트.
    var isBookPickerPresented = false
    private(set) var bookPicker: BookPickerModel?
    /// 버릴지 묻는 묶음.
    var discardTarget: DrawerItem?
    /// 버리기 실패 문구.
    private(set) var message: String?

    /// 서랍 안 사진 수 합.
    var pageCount: Int { items.reduce(0) { $0 + $1.photoCount } }

    private let api: any DrawerAPI
    private let cancelAPI: any SessionCancelAPI
    private let makeBookPicker:
        @MainActor (_ startAPI: any SessionStartAPI, _ onStarted: @escaping @MainActor (String) -> Void) ->
            BookPickerModel
    /// 책을 정한 묶음을 되짚어 보기로 연다. 서랍 화면이 다 닫힌 뒤 부른다.
    private let openReview: @MainActor (_ sessionId: String) -> Void
    private var pickingSessionId: String?
    private var reviewAfterDismiss: String?
    private var loadGeneration = 0

    init(
        api: any DrawerAPI,
        cancelAPI: any SessionCancelAPI,
        makeBookPicker:
            @escaping @MainActor (any SessionStartAPI, @escaping @MainActor (String) -> Void) -> BookPickerModel,
        openReview: @escaping @MainActor (String) -> Void
    ) {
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
            let items = try await api.drawer()
            guard generation == loadGeneration else { return }
            DSMotion.perform { self.items = items }
            loadFailed = false
        } catch {
            guard generation == loadGeneration else { return }
            loadFailed = items.isEmpty
        }
    }

    /// 로그아웃.
    func clear() {
        items = []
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
        bookPicker = makeBookPicker(SetBookStartAPI(api: api, sessionId: item.sessionId)) { [weak self] id in
            self?.bookSet(sessionId: id)
        }
        isBookPickerPresented = true
    }

    private func bookSet(sessionId: String) {
        items.removeAll { $0.sessionId == sessionId }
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
        message = nil
        discardTarget = item
    }

    /// "버리기": 묶음과 사진을 지운다(`POST /sessions/{id}/cancel`).
    func discard() async {
        guard let item = discardTarget else { return }
        discardTarget = nil
        do {
            try await cancelAPI.cancelSession(id: item.sessionId)
            DSMotion.perform { self.items.removeAll { $0.sessionId == item.sessionId } }
        } catch APIError.server(status: 404, _, _) {
            items.removeAll { $0.sessionId == item.sessionId }
        } catch {
            message = ErrorText.message(for: error)
        }
    }
}

/// 책 고르기 시트의 "책을 누르면 시작"을 "이 묶음에 책 정하기"로 바꾼다.
private struct SetBookStartAPI: SessionStartAPI {
    let api: any DrawerAPI
    let sessionId: String

    func startSession(bookId: String) async throws -> ReadingSession {
        try await api.setSessionBook(sessionId: sessionId, bookId: bookId)
    }
}

/// 서랍 API가 없는 자리(미리 보기, 서랍을 보지 않는 테스트).
struct NoDrawerAPI: DrawerAPI {
    func startDrawerSession() async throws -> ReadingSession { throw APIError.unexpected(status: 0) }
    func drawer() async throws -> [DrawerItem] { [] }
    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        throw APIError.unexpected(status: 0)
    }
}
