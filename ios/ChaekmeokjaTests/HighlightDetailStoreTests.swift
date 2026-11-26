import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// 문장 상세(S13)에서 고치고 지운 결과가 `DataStore`에 바로 들어가는지(SEO-165).
/// 옛 `onChange`(`HighlightChange`) 판정을 같은 시나리오의 store 상태로 바꿔 본다. 화면 모델은 `DataStore` init만 쓴다.
@Suite
@MainActor
struct HighlightDetailStoreTests {
    private static let validationFailed = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "문장은 2000자까지 쓸 수 있어요")
    private static let invalidPage = APIError.server(
        status: 422, code: "VALIDATION_FAILED", message: "쪽수는 1에서 9999 사이로 적어 주세요")
    private static let pageConflict = APIError.server(status: 409, code: "CONFLICT", message: "사진을 아직 분석하고 있어요")
    private static let offline = APIError.network(.notConnectedToInternet)

    // MARK: 문장 고치기 (옛 HighlightEditTests)

    @Test(
        "SEO-165 V6 S13에서 hl_2를 \"  새 글  \"로 저장, 200 → store의 hl_2 글 \"새 글\", 쪽수 2 그대로, 시트 닫힘. 대조군: 저장 전 \"문장 2\", hl_3은 \"문장 3\" 그대로"
    )
    func editSuccessUpdatesStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let model = Self.model(store)
        await model.onAppear()
        // 대조군: 저장 전.
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")

        model.startEdit()
        model.editText = "  새 글  "
        await model.saveEdit()

        #expect(server.editCalls.map(\.text) == ["새 글"])
        #expect(!model.isEditSheetPresented)
        #expect(store.highlight(id: "hl_2")?.text == "새 글")
        #expect(store.highlight(id: "hl_2")?.page == 2)
        #expect(store.highlightDetail(id: "hl_2")?.text == "새 글")
        #expect(store.highlight(id: "hl_3")?.text == "문장 3")
    }

    @Test(
        "SEO-165 V7 응답 전 저장 두 번 → PATCH 1번, 풀린 뒤 store의 hl_2 글 \"새 글\". 대조군: 응답 전에는 store \"문장 2\"",
        .timeLimit(.minutes(1))
    )
    func doubleEditSendsOnce() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let model = Self.model(store)
        await model.onAppear()
        model.startEdit()
        model.editText = "새 글"
        server.hold(.edit, call: 1)

        let first = Task { await model.saveEdit() }
        await server.arrival(.edit, calls: 1)
        #expect(!model.canSaveEdit)
        await model.saveEdit()
        #expect(server.callCount(.edit) == 1)
        // 대조군: 응답 전에는 그대로.
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")

        server.release(.edit, call: 1)
        await first.value

        #expect(server.callCount(.edit) == 1)
        #expect(store.highlight(id: "hl_2")?.text == "새 글")
    }

    @Test(
        "SEO-165 V8 저장 422 → 서버 message, 시트 그대로, store의 hl_2 \"문장 2\" 그대로 / 연결 실패 → \"인터넷에 연결되어 있지 않아요\", store 그대로. 대조군: 다시 저장 200 → store \"새 글\""
    )
    func editFailureKeepsStore() async throws {
        for (error, message) in [
            (Self.validationFailed, "문장은 2000자까지 쓸 수 있어요"), (Self.offline, "인터넷에 연결되어 있지 않아요"),
        ] {
            let server = StoreFakeHighlightServer(StoreFixtures.highlights)
            server.scriptEdit(.failure(error))
            let store = try await Self.loadedStore(server)
            let model = Self.model(store)
            await model.onAppear()
            model.startEdit()
            model.editText = "새 글"

            await model.saveEdit()

            #expect(server.callCount(.edit) == 1)
            #expect(model.editError == message)
            #expect(model.isEditSheetPresented)
            #expect(store.highlight(id: "hl_2")?.text == "문장 2", "\(message)")
            #expect(store.highlightDetail(id: "hl_2")?.text == "문장 2", "\(message)")

            // 대조군: 다시 저장하면 성공해 store가 바뀐다.
            await model.saveEdit()

            #expect(server.callCount(.edit) == 2)
            #expect(store.highlight(id: "hl_2")?.text == "새 글", "\(message)")
        }
    }

    // MARK: 쪽수 고치기 (옛 HighlightPageDeleteTests V33·V64·V34)

    @Test(
        "SEO-165 V9 쪽수 2 → 200 저장, 응답 200 → store의 hl_2 쪽수 200, 글 \"문장 2\" 그대로 / 비우고 저장, 응답 null → store 쪽수 nil. 대조군: 저장 전 쪽수 2, hl_3 쪽수 3 그대로"
    )
    func pageSaveUpdatesStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let photos = StorePagePhotosAPI(results: [.success(200), .success(nil)])
        let model = Self.model(store, photosAPI: photos)
        await model.onAppear()
        // 대조군: 저장 전.
        #expect(store.highlight(id: "hl_2")?.page == 2)

        model.startPageEdit()
        model.pageText = "200"
        await model.savePage()

        #expect(photos.calls == [StorePageCall(photoId: "ph_hl_2", page: 200)])
        #expect(store.highlight(id: "hl_2")?.page == 200)
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")
        #expect(store.highlight(id: "hl_3")?.page == 3)

        model.startPageEdit()
        model.pageText = ""
        await model.savePage()

        #expect(photos.calls.last == StorePageCall(photoId: "ph_hl_2", page: nil))
        #expect(store.highlight(id: "hl_2")?.page == nil)
        #expect(store.highlight(id: "hl_2")?.text == "문장 2")
    }

    @Test(
        "SEO-165 V10 쪽수 저장 응답 전 두 번 → PATCH 1번, 그 응답이 연결 실패 → store 쪽수 2 그대로. 대조군: 다시 저장 200 → PATCH 합 2번, store 쪽수 200",
        .timeLimit(.minutes(1))
    )
    func doublePageSaveSendsOnce() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let photos = StorePagePhotosAPI(results: [.failure(Self.offline), .success(200)], holdFirst: true)
        let model = Self.model(store, photosAPI: photos)
        await model.onAppear()
        model.startPageEdit()
        model.pageText = "200"

        let first = Task { await model.savePage() }
        await photos.arrival(calls: 1)
        await model.savePage()
        #expect(photos.calls.count == 1)

        photos.release()
        await first.value

        #expect(photos.calls.count == 1)
        #expect(model.isPageErrorPresented)
        #expect(store.highlight(id: "hl_2")?.page == 2)

        // 대조군: 실패 뒤 다시 저장.
        model.pageText = "200"
        await model.savePage()

        #expect(photos.calls.count == 2)
        #expect(store.highlight(id: "hl_2")?.page == 200)
    }

    @Test(
        "SEO-165 V11 쪽수 저장 422 → 서버 message, store 쪽수 2 그대로 / 409 → \"지금은 쪽수를 고칠 수 없어요\", store 그대로. 대조군: 같은 화면에서 다시 저장 200 → store 쪽수 200"
    )
    func pageFailureKeepsStore() async throws {
        for (error, message) in [
            (Self.invalidPage, "쪽수는 1에서 9999 사이로 적어 주세요"), (Self.pageConflict, "지금은 쪽수를 고칠 수 없어요"),
        ] {
            let server = StoreFakeHighlightServer(StoreFixtures.highlights)
            let store = try await Self.loadedStore(server)
            let photos = StorePagePhotosAPI(results: [.failure(error), .success(200)])
            let model = Self.model(store, photosAPI: photos)
            await model.onAppear()
            model.startPageEdit()
            model.pageText = "200"

            await model.savePage()

            #expect(photos.calls.count == 1)
            #expect(model.isPageErrorPresented)
            #expect(model.pageError == message)
            #expect(store.highlight(id: "hl_2")?.page == 2, "\(message)")

            // 대조군: 다시 저장하면 store가 바뀐다.
            model.pageText = "200"
            await model.savePage()

            #expect(photos.calls.count == 2)
            #expect(store.highlight(id: "hl_2")?.page == 200, "\(message)")
        }
    }

    // MARK: 지우기 (옛 HighlightPageDeleteTests V35·V36, FailureCopyTests V13)

    @Test(
        "SEO-165 V12 \"취소\" → DELETE 0번, store에 hl_2 그대로, 닫힘 0번 / \"지우기\" 204 → DELETE 1번, store에서 hl_2 빠짐(highlight nil, 지움 표시), 닫힘 1번. 대조군: hl_3은 store에 남음"
    )
    func deleteRemovesFromStore() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let dismiss = StoreDismissCounter()
        let model = Self.model(store, onDismiss: { dismiss.count += 1 })
        await model.onAppear()

        model.startDelete()
        model.cancelDelete()

        #expect(server.deleteIDs.isEmpty)
        #expect(store.highlight(id: "hl_2") != nil)
        #expect(!store.isHighlightDeleted(id: "hl_2"))
        #expect(dismiss.count == 0)

        model.startDelete()
        await model.confirmDelete()

        #expect(server.deleteIDs == ["hl_2"])
        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.highlightDetail(id: "hl_2") == nil)
        #expect(store.isHighlightDeleted(id: "hl_2"))
        #expect(dismiss.count == 1)
        // 대조군: 다른 문장은 남는다.
        #expect(store.highlight(id: "hl_3")?.text == "문장 3")
        #expect(!store.isHighlightDeleted(id: "hl_3"))
    }

    @Test(
        "SEO-165 V13 DELETE 404 → 204와 같이 store에서 hl_2 빠짐, 닫힘 1번 / 500 → \"지우지 못했어요. 다시 해 주세요\", store에 hl_2 남음, 지움 표시 없음, 닫힘 0번"
    )
    func deleteResultsDecideStore() async throws {
        // 404 → 204와 같음
        let goneServer = StoreFakeHighlightServer(StoreFixtures.highlights)
        goneServer.scriptDelete(.failure(StoreFixtures.notFound))
        let goneStore = try await Self.loadedStore(goneServer)
        let goneDismiss = StoreDismissCounter()
        let gone = Self.model(goneStore, onDismiss: { goneDismiss.count += 1 })
        await gone.onAppear()
        gone.startDelete()
        await gone.confirmDelete()

        #expect(goneServer.deleteIDs == ["hl_2"])
        #expect(goneStore.highlight(id: "hl_2") == nil)
        #expect(goneStore.isHighlightDeleted(id: "hl_2"))
        #expect(goneDismiss.count == 1)

        // 500 → 남음
        let failedServer = StoreFakeHighlightServer(StoreFixtures.highlights)
        failedServer.scriptDelete(.failure(StoreFixtures.serverError))
        let failedStore = try await Self.loadedStore(failedServer)
        let failedDismiss = StoreDismissCounter()
        let failed = Self.model(failedStore, onDismiss: { failedDismiss.count += 1 })
        await failed.onAppear()
        failed.startDelete()
        await failed.confirmDelete()

        #expect(failedServer.deleteIDs == ["hl_2"])
        #expect(failed.isDeleteErrorPresented)
        #expect(failed.deleteError == "지우지 못했어요. 다시 해 주세요")
        #expect(failedStore.highlight(id: "hl_2")?.text == "문장 2")
        #expect(failedStore.highlightDetail(id: "hl_2")?.text == "문장 2")
        #expect(!failedStore.isHighlightDeleted(id: "hl_2"))
        #expect(failed.phase == .loaded)
        #expect(failedDismiss.count == 0)
    }

    @Test(
        "SEO-165 V14 응답 전 \"지우기\" 두 번 → DELETE 1번, 풀린 뒤 store에서 hl_2 빠짐, 닫힘 1번. 대조군: 응답 전에는 store에 남음",
        .timeLimit(.minutes(1))
    )
    func doubleDeleteSendsOnce() async throws {
        let server = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = try await Self.loadedStore(server)
        let dismiss = StoreDismissCounter()
        let model = Self.model(store, onDismiss: { dismiss.count += 1 })
        await model.onAppear()
        model.startDelete()
        server.hold(.delete, call: 1)

        let first = Task { await model.confirmDelete() }
        await server.arrival(.delete, calls: 1)
        await model.confirmDelete()
        #expect(server.callCount(.delete) == 1)
        // 대조군: 응답 전에는 남는다.
        #expect(store.highlight(id: "hl_2") != nil)

        server.release(.delete, call: 1)
        await first.value

        #expect(server.deleteIDs == ["hl_2"])
        #expect(store.highlight(id: "hl_2") == nil)
        #expect(store.isHighlightDeleted(id: "hl_2"))
        #expect(dismiss.count == 1)
    }

    // MARK: - 도우미

    /// 문장 넷(`StoreFixtures.highlights`)을 받아 둔 store. 다른 문장이 그대로인지 볼 수 있다.
    private static func loadedStore(_ server: StoreFakeHighlightServer) async throws -> DataStore {
        let store = StoreFixtures.store(server)
        _ = try await store.loadHighlights(bookId: nil, query: nil, cursor: nil)
        return store
    }

    private static func model(
        _ store: DataStore,
        id: String = "hl_2",
        photosAPI: any PhotosAPI = NoPhotosAPI(),
        onDismiss: @escaping @MainActor () -> Void = {}
    ) -> HighlightDetailModel {
        let now = StoreFixtures.now
        return HighlightDetailModel(
            id: id,
            store: store,
            now: { now },
            timeZone: StoreFixtures.seoul,
            editMaxLength: 2000,
            photosAPI: photosAPI,
            onDismiss: onDismiss
        )
    }
}

/// 닫힘 횟수.
@MainActor
private final class StoreDismissCounter {
    var count = 0
}

/// `changePageNumber` 한 번의 입력.
private struct StorePageCall: Sendable, Equatable {
    let photoId: String
    let page: Int?
}

/// `PATCH /photos/{photoId}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
///
/// `holdFirst`이면 첫 호출이 `release()` 때까지 끝나지 않는다. `arrival(calls:)`는 호출이 그 수만큼 닿으면 돌아온다.
private final class StorePagePhotosAPI: PhotosAPI, Sendable {
    private struct State {
        var results: [Result<Int?, APIError>]
        var calls: [StorePageCall] = []
        var holdFirst: Bool
        var held: CheckedContinuation<Void, Never>?
        var waiters: [(count: Int, continuation: CheckedContinuation<Void, Never>)] = []
    }

    private let state: Mutex<State>

    init(results: [Result<Int?, APIError>], holdFirst: Bool = false) {
        self.state = Mutex(State(results: results, holdFirst: holdFirst))
    }

    var calls: [StorePageCall] { state.withLock { $0.calls } }

    /// 멈춘 첫 호출을 끝내고, 뒤로는 멈추지 않는다.
    func release() {
        let held = state.withLock { state in
            state.holdFirst = false
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    /// 호출이 `count`번 닿으면 돌아온다. 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    func arrival(calls count: Int) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if state.calls.count >= count { return true }
                state.waiters.append((count, continuation))
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
    }

    func imageURL(photoId: String) async throws -> PhotoImageURL {
        throw APIError.server(status: 500, code: "INTERNAL_ERROR", message: "이 테스트에서 쓰지 않아요")
    }

    func changePageNumber(photoId: String, page: Int?) async throws -> Int? {
        let (result, arrived, shouldHold) = state.withLock { state in
            state.calls.append(StorePageCall(photoId: photoId, page: page))
            let number = state.calls.count
            let result: Result<Int?, APIError>
            if state.results.isEmpty {
                result = .failure(APIError.server(status: 500, code: "INTERNAL_ERROR", message: "넣은 결과가 없어요"))
            } else {
                result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            }
            let arrived = state.waiters.filter { $0.count <= number }.map(\.continuation)
            state.waiters.removeAll { $0.count <= number }
            return (result, arrived, state.holdFirst && number == 1)
        }
        for waiter in arrived {
            waiter.resume()
        }
        if shouldHold {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                let resumeNow = state.withLock { state -> Bool in
                    guard state.holdFirst else { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}
