import APIClient
import Foundation
import Observation
import Testing

@testable import Chaekmeokja

/// 해보기를 보이는 화면 4개(해보기 목록, S18, S15, S13)가 한 `DataStore`를 읽는지(SEO-159).
/// 한 곳에서 해보기 상태를 바꾸거나 지우거나 되살리면 다른 화면이 다시 받지 않고 새 값을 보인다.
@Suite
@MainActor
struct DataStoreActionScreensTests {
    // MARK: - 화면 모델이 DataStore를 읽음

    @Test(
        "MY-06 해보기 목록이 store로 [act_1, act_2, act_4] → 다른 곳에서 updateAction(act_2 문구 \"새 문구\"), deleteAction(act_4) → 줄 [act_1, act_2], act_2 \"새 문구\", GET /actions 0번 더. 대조군: act_1 문구 그대로"
    )
    func actionListReadsFromStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let list = Self.actionList(store)
        await list.appear()
        try #require(list.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])
        let getsBefore = server.getCount

        _ = try await store.updateAction(id: "act_2", content: "새 문구", status: nil)
        try await store.deleteAction(id: "act_4")

        #expect(list.todoRows.map(\.id) == ["act_1", "act_2"])
        #expect(list.todoRows.first { $0.id == "act_2" }?.content == "새 문구")
        #expect(server.getCount == getsBefore)

        // 대조군
        #expect(list.todoRows.first { $0.id == "act_1" }?.content == "물 한 잔 마시기")
    }

    @Test(
        "MY-07 S18이 store로 act_1을 엶(\"해볼 것\") → 다른 곳에서 updateAction(act_1, done) → header \"해본 것\", GET /actions/{id} 0번 더. 대조군: 문구 그대로"
    )
    func actionDetailReadsFromStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let detail = Self.actionDetail(store)
        await detail.onAppear()
        try #require(detail.header == "해볼 것")
        #expect(server.detailIDs == ["act_1"])

        _ = try await store.updateAction(id: "act_1", content: nil, status: .done)

        #expect(detail.header == "해본 것")
        #expect(detail.content == "물 한 잔 마시기")
        #expect(server.detailIDs == ["act_1"])
    }

    @Test(
        "LIB-04 S15가 store로 bk_1의 해보기 act_1·act_2(해볼 것)·act_3(해본 것) → 다른 곳에서 updateAction(act_2, done) → act_2 줄 isDone, GET /actions 0번 더. 대조군: act_1은 해볼 것 그대로"
    )
    func bookDetailReadsActionsFromStore() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let book = Self.bookDetail(store)
        await book.onAppear()
        try #require(Set(book.actionRows.map(\.id)) == ["act_1", "act_2", "act_3"])
        #expect(book.actionRows.first { $0.id == "act_2" }?.isDone == false)
        #expect(book.actionRows.first { $0.id == "act_3" }?.isDone == true)
        let getsBefore = server.getCount

        _ = try await store.updateAction(id: "act_2", content: nil, status: .done)

        #expect(book.actionRows.first { $0.id == "act_2" }?.isDone == true)
        #expect(server.getCount == getsBefore)

        // 대조군
        #expect(book.actionRows.first { $0.id == "act_1" }?.isDone == false)
        #expect(book.actionRows.first { $0.id == "act_3" }?.isDone == true)
    }

    @Test(
        "MY-03 S13이 store로 hl_1을 엶(해보기 act_1 해볼 것) → 다른 곳에서 updateAction(act_1, done) → actions의 act_1 isDone, GET /highlights/{id} 0번 더. 대조군: 바꾸기 전 isDone false"
    )
    func highlightDetailReadsActionsFromStore() async throws {
        let actions = StoreFakeActionServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        highlights.scriptDetail(.success(StoreActionFixtures.highlightOneDetail))
        let store = StoreActionFixtures.store(actions, highlights: highlights)
        let model = HighlightDetailModel(id: "hl_1", store: store)
        await model.onAppear()

        // 대조군: 바꾸기 전.
        try #require(model.actions.map(\.id) == ["act_1"])
        #expect(model.actions.first?.isDone == false)
        let detailCalls = highlights.callCount(.detail)

        _ = try await store.updateAction(id: "act_1", content: nil, status: .done)

        #expect(model.actions.map(\.id) == ["act_1"])
        #expect(model.actions.first?.isDone == true)
        #expect(model.actions.first?.content == "물 한 잔 마시기")
        #expect(highlights.callCount(.detail) == detailCalls)
    }

    // MARK: - 화면끼리

    @Test(
        "MY-07 목록·S15·S18이 한 store를 씀, S18에서 act_1 \"해봤어요\" → PATCH 응답 직후, 다시 받은 GET이 오기 전에 목록과 S15의 act_1 줄이 isDone. 대조군: 바꾸기 전 isDone false, act_2는 해볼 것 그대로",
        .timeLimit(.minutes(1))
    )
    func toggleShowsOnOtherScreensBeforeRefetch() async throws {
        let actions = StoreFakeActionServer()
        let books = StoreFakeBookServer()
        let highlights = StoreFakeHighlightServer(StoreFixtures.highlights)
        let store = StoreActionFixtures.store(actions, books: books, highlights: highlights)
        let list = Self.actionList(store)
        let book = Self.bookDetail(store)
        let detail = Self.actionDetail(store)
        await list.appear()
        await book.onAppear()
        await detail.onAppear()

        // 대조군: 바꾸기 전.
        try #require(list.todoRows.first { $0.id == "act_1" }?.isDone == false)
        try #require(book.actionRows.first { $0.id == "act_1" }?.isDone == false)
        let actionGets = actions.getCount

        // 이제부터 오는 GET은 풀 때까지 돌아오지 않는다.
        actions.holdFromNextCall(.list, .detail)
        books.holdFromNextCall(.list, .all, .detail)
        highlights.holdFromNextCall(.list, .detail)
        let toggling = Task { await detail.toggleStatus() }
        await actions.arrival(.update, calls: 1)
        await Self.waitUntil {
            list.todoRows.first { $0.id == "act_1" }?.isDone == true
                && book.actionRows.first { $0.id == "act_1" }?.isDone == true
        }

        #expect(actions.updateCalls == [.init(id: "act_1", content: nil, status: .done)])
        #expect(list.todoRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(book.actionRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(actions.getCount == actionGets)
        #expect(detail.header == "해본 것")

        // 대조군: 다른 해보기는 그대로.
        #expect(list.todoRows.first { $0.id == "act_2" }?.isDone == false)
        #expect(book.actionRows.first { $0.id == "act_2" }?.isDone == false)

        actions.releaseAll()
        books.releaseAll()
        highlights.releaseAll()
        await toggling.value
        #expect(list.todoRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(book.actionRows.first { $0.id == "act_1" }?.isDone == true)
    }

    @Test(
        "MY-09 목록에서 act_2를 지운 뒤 실행 취소 → 줄 [act_1, act_2, act_4], restore 1번. 대조군: 실행 취소 없이는 다시 불러와도 [act_1, act_4]"
    )
    func deleteThenUndoShowsAgain() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let list = Self.actionList(store)
        await list.appear()
        try #require(list.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])

        await list.delete(id: "act_2")
        #expect(server.deleteIDs == ["act_2"])
        #expect(list.todoRows.map(\.id) == ["act_1", "act_4"])
        try #require(list.canUndo)

        await list.undo()

        #expect(server.restoreIDs == ["act_2"])
        #expect(list.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])
        #expect(store.action(id: "act_2")?.content == "책상 정리하기")
        #expect(!store.isActionDeleted(id: "act_2"))

        // 대조군: 실행 취소하지 않으면 빠진 채 남는다.
        let otherServer = StoreFakeActionServer()
        let otherStore = StoreActionFixtures.store(otherServer)
        let other = Self.actionList(otherStore)
        await other.appear()
        await other.delete(id: "act_2")
        #expect(other.todoRows.map(\.id) == ["act_1", "act_4"])
        await other.appear()
        #expect(other.todoRows.map(\.id) == ["act_1", "act_4"])
        #expect(otherStore.action(id: "act_2") == nil)
        #expect(otherServer.restoreIDs.isEmpty)
    }

    @Test("MY-09 act_2를 지운 뒤 실행 취소를 두 번 겹쳐 누름 → restore 1번, act_2 줄 1개. 대조군: 한 번은 되살림")
    func doubleUndoRestoresOnce() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let list = Self.actionList(store)
        await list.appear()
        await list.delete(id: "act_2")
        try #require(list.canUndo)

        let first = Task { await list.undo() }
        let second = Task { await list.undo() }
        await first.value
        await second.value

        #expect(server.restoreIDs == ["act_2"])
        #expect(list.todoRows.filter { $0.id == "act_2" }.count == 1)
        #expect(!list.canUndo)

        // 대조군
        #expect(store.action(id: "act_2")?.content == "책상 정리하기")
    }

    @Test(
        "MY-09 목록·S15가 한 store를 씀, 목록에서 act_2를 지움 → S15 줄에 act_2 없음, 실행 취소 → S15 줄에 act_2 다시, S15의 GET /actions 0번 더. 대조군: act_1은 늘 있음"
    )
    func deleteAndUndoShowOnBookDetail() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let list = Self.actionList(store)
        let book = Self.bookDetail(store)
        await list.appear()
        await book.onAppear()
        try #require(Set(book.actionRows.map(\.id)) == ["act_1", "act_2", "act_3"])
        let bookGets = Self.bookListCalls(server)

        await list.delete(id: "act_2")

        #expect(Set(book.actionRows.map(\.id)) == ["act_1", "act_3"])

        await list.undo()

        #expect(server.restoreIDs == ["act_2"])
        #expect(Set(book.actionRows.map(\.id)) == ["act_1", "act_2", "act_3"])
        #expect(book.actionRows.first { $0.id == "act_2" }?.isDone == false)
        #expect(Self.bookListCalls(server) == bookGets)
    }

    // MARK: - 옛 알림

    @Test(
        "MY-07 store로 만든 S18의 상태 바꾸기 → 옛 알림 onChange [.action(act_1)], 목록 체크 → [.action(act_2)]. 대조군: PATCH 500이면 부르지 않음"
    )
    func oldNotificationStillFires() async throws {
        let server = StoreFakeActionServer()
        let store = StoreActionFixtures.store(server)
        let detailChanges = Recorder()
        let detail = Self.actionDetail(store, onChange: { detailChanges.changes.append($0) })
        await detail.onAppear()

        // 대조군: 실패하면 알리지 않는다.
        server.scriptUpdate(.failure(StoreFixtures.serverError))
        await detail.toggleStatus()
        #expect(detailChanges.changes.isEmpty)

        await detail.toggleStatus()
        #expect(detailChanges.changes == [.action(id: "act_1")])

        let listChanges = Recorder()
        let list = Self.actionList(store)
        list.onChange = { listChanges.changes.append($0) }
        await list.appear()
        await list.toggle(id: "act_2")
        #expect(listChanges.changes == [.action(id: "act_2")])
    }

    // MARK: - 도우미

    @MainActor
    private final class Recorder {
        var changes: [DataChange] = []
    }

    /// 조건이 참이 될 때까지 기다린다. 시계로 기다리지 않고 `@Observable` 값이 바뀔 때마다 다시 본다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    private static func waitUntil(_ condition: @escaping @MainActor () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    continuation.resume()
                }
            }
        }
    }

    /// S15가 부르는 `GET /actions?bookId=bk_1`의 수.
    private static func bookListCalls(_ server: StoreFakeActionServer) -> Int {
        server.listCalls.filter { $0.bookId == "bk_1" }.count
    }

    /// 띠가 저절로 숨지 않게 손으로 미는 시계를 쓴다.
    private static func actionList(_ store: DataStore) -> ActionListModel {
        let now = StoreFixtures.now
        return ActionListModel(
            store: store,
            bookId: nil,
            now: { now },
            timeZone: StoreFixtures.seoul,
            clock: ManualClock(),
            isVoiceOverRunning: { false }
        )
    }

    private static func actionDetail(
        _ store: DataStore, onChange: @escaping @MainActor (DataChange) -> Void = { _ in }
    ) -> ActionDetailModel {
        let now = StoreFixtures.now
        return ActionDetailModel(
            id: "act_1",
            store: store,
            contentMaxLength: nil,
            openRoute: { _ in },
            onDeleted: { _ in },
            now: { now },
            timeZone: StoreFixtures.seoul,
            onChange: onChange
        )
    }

    private static func bookDetail(_ store: DataStore) -> BookDetailModel {
        let now = StoreFixtures.now
        return BookDetailModel(
            id: "bk_1",
            store: store,
            titleMaxLength: nil,
            authorMaxLength: nil,
            openRoute: { _ in },
            onBookChanged: {},
            onDeleted: {},
            now: { now },
            timeZone: StoreFixtures.seoul,
            sessionStartAPI: NoSessionStartAPI(),
            presentSession: { _ in }
        )
    }
}
