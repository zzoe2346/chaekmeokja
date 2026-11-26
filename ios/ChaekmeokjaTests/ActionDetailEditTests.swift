import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ActionDetailEditTests {
    private typealias Fixtures = ActionListFixtures

    @Test(
        "MY-08 V1 해보기 상세 불러옴 → 고치기 꺼짐, startEditing() → 고치기 열림, editText는 지금 문구 / cancelEditing() → 고치기 닫힘, PATCH 0번"
    )
    func startAndCancelEditing() async throws {
        let api = FakeActionsAPI(
            todo: [],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let harness = ActionDetailHarness(actionsAPI: api, contentMaxLength: 200)

        await harness.model.onAppear()
        try #require(harness.model.phase == .loaded)
        #expect(harness.model.isEditing == false)

        harness.model.startEditing()
        #expect(harness.model.isEditing == true)
        #expect(harness.model.editText == "오늘 2분만 읽기")
        #expect(harness.model.editText == harness.model.content)

        harness.model.cancelEditing()
        #expect(harness.model.isEditing == false)

        await harness.settle()
        #expect(api.updateCalls.isEmpty)
    }

    @Test(
        "MY-08 V2 고치기 시작 직후 → 저장 꺼짐 / \"  오늘 2분만 읽기  \"(앞뒤 공백만 다름) → 꺼짐 / \"새 문구\" → 켜짐. 대조군: 저장 응답 전 → 꺼짐"
    )
    func saveNeedsChangeFromStart() async throws {
        let api = FakeActionsAPI(
            todo: [],
            updates: [.success(Fixtures.todo("act_1", content: "새 문구"))],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))],
            holdUpdates: true
        )
        let harness = ActionDetailHarness(actionsAPI: api, contentMaxLength: 200)

        await harness.model.onAppear()
        harness.model.startEditing()

        // 시작 직후(처음 값 그대로)
        #expect(harness.model.editText == "오늘 2분만 읽기")
        #expect(harness.model.canSaveEdit == false)

        // 앞뒤 공백만 다름
        harness.model.editText = "  오늘 2분만 읽기  "
        #expect(harness.model.canSaveEdit == false)

        // 바뀜
        harness.model.editText = "새 문구"
        #expect(harness.model.canSaveEdit == true)

        // 대조군: 요청 중(saveEdit() 응답 전)
        let saving = Task { await harness.model.saveEdit() }
        await harness.waitForUpdateCalls(1)
        try #require(api.updateCalls.count == 1)
        #expect(harness.model.canSaveEdit == false)

        api.releaseUpdates()
        await saving.value
        #expect(api.updateCalls == [ActionUpdateCall(id: "act_1", content: "새 문구", status: nil)])
    }

    @Test(
        "LIB-05 V5 책 titleMaxLength 10: 제목 \"새 제목\" → \"4 / 10\", 상한 nil → nil / 해보기 contentMaxLength 5: \"다섯글자요\" → \"5 / 5\", 저장 켜짐, \"여섯글자예요\" → \"6 / 5\", 저장 꺼짐"
    )
    func bookAndActionCounterText() async throws {
        // 책
        let book = BookEditHarness(
            book: BookDetailFixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어"),
            bookEditAPI: FakeBookEditAPI(),
            titleMaxLength: 10
        )
        await book.model.onAppear()
        book.model.startEditing()
        book.model.editTitle = "새 제목"
        #expect(book.model.editTitleCounterText == "4 / 10")

        let bookNoLimit = BookEditHarness(
            book: BookDetailFixtures.book(title: "아주 작은 습관의 힘", author: "제임스 클리어"),
            bookEditAPI: FakeBookEditAPI(),
            titleMaxLength: nil
        )
        await bookNoLimit.model.onAppear()
        bookNoLimit.model.startEditing()
        bookNoLimit.model.editTitle = "새 제목"
        #expect(bookNoLimit.model.editTitleCounterText == nil)

        #expect(book.bookEditAPI.updateCalls.isEmpty)
        #expect(bookNoLimit.bookEditAPI.updateCalls.isEmpty)

        // 해보기
        let api = FakeActionsAPI(
            todo: [],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
        )
        let action = ActionDetailHarness(actionsAPI: api, contentMaxLength: 5)
        await action.model.onAppear()
        action.model.startEditing()

        action.model.editText = "다섯글자요"
        #expect(action.model.editCounterText == "5 / 5")
        #expect(action.model.canSaveEdit == true)

        action.model.editText = "여섯글자예요"
        #expect(action.model.editCounterText == "6 / 5")
        #expect(action.model.canSaveEdit == false)

        #expect(api.updateCalls.isEmpty)
    }

    @Test(
        "MY-08 V7 상태 바꾸기 응답 전, 지우기 응답 전, 고치기 저장 응답 전 → 각각 메뉴 꺼짐. 대조군: 각 요청이 끝난 뒤 → 켜짐"
    )
    func menuDisabledDuringRequests() async throws {
        // 상태 바꾸기
        let statusAPI = FakeActionsAPI(
            todo: [],
            updates: [.success(Fixtures.done("act_1", content: "오늘 2분만 읽기"))],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))],
            holdUpdates: true
        )
        let status = ActionDetailHarness(actionsAPI: statusAPI, contentMaxLength: 200)
        await status.model.onAppear()

        let toggling = Task { await status.model.toggleStatus() }
        await status.waitForUpdateCalls(1)
        try #require(statusAPI.updateCalls.count == 1)
        #expect(status.model.isMenuEnabled == false)

        statusAPI.releaseUpdates()
        await toggling.value
        #expect(status.model.isMenuEnabled == true)

        // 지우기 (응답은 500으로 끝나 상세에 남는다)
        let deleteAPI = HeldDeleteActionsAPI(
            base: FakeActionsAPI(
                todo: [],
                details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))]
            ),
            deleteResult: .failure(Fixtures.serverError)
        )
        let deleting = ActionDetailModel(
            id: "act_1",
            store: DataStore(actionsAPI: deleteAPI),
            contentMaxLength: 200,
            openRoute: { _ in },
            onDeleted: { _ in },
            now: { ActionListFixtures.now },
            timeZone: ActionListFixtures.seoul
        )
        await deleting.onAppear()
        try #require(deleting.phase == .loaded)

        let deleteTask = Task { await deleting.delete() }
        await Self.waitUntil { deleteAPI.deleteCalls.count >= 1 }
        try #require(deleteAPI.deleteCalls == ["act_1"])
        #expect(deleting.isMenuEnabled == false)

        deleteAPI.releaseDeletes()
        await deleteTask.value
        #expect(deleting.isMenuEnabled == true)

        // 고치기 저장
        let editAPI = FakeActionsAPI(
            todo: [],
            updates: [.success(Fixtures.todo("act_1", content: "새 문구"))],
            details: [.success(Fixtures.todo("act_1", content: "오늘 2분만 읽기"))],
            holdUpdates: true
        )
        let edit = ActionDetailHarness(actionsAPI: editAPI, contentMaxLength: 200)
        await edit.model.onAppear()
        edit.model.startEditing()
        edit.model.editText = "새 문구"

        let saving = Task { await edit.model.saveEdit() }
        await edit.waitForUpdateCalls(1)
        try #require(editAPI.updateCalls.count == 1)
        #expect(edit.model.isMenuEnabled == false)

        editAPI.releaseUpdates()
        await saving.value
        #expect(edit.model.isMenuEnabled == true)
    }

    // MARK: - 도우미

    /// `condition`이 참이 될 때까지 다른 작업이 돌 틈을 준다.
    private static func waitUntil(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }
}

/// `deleteAction`을 `releaseDeletes()`까지 붙잡아 두는 `ActionsAPI` 가짜. 나머지 호출은 `base`에 넘긴다.
final class HeldDeleteActionsAPI: ActionsAPI, Sendable {
    private struct State {
        var deleteCalls: [String] = []
        var released = false
        var held: [CheckedContinuation<Void, Never>] = []
    }

    private let base: FakeActionsAPI
    private let deleteResult: Result<Void, APIError>
    private let state = Mutex(State())

    init(base: FakeActionsAPI, deleteResult: Result<Void, APIError>) {
        self.base = base
        self.deleteResult = deleteResult
    }

    /// 받은 `DELETE /actions/{id}`의 id, 받은 순서대로.
    var deleteCalls: [String] {
        state.withLock { $0.deleteCalls }
    }

    /// 붙잡아 둔 `deleteAction`을 모두 끝낸다.
    func releaseDeletes() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = []
            return held
        }
        for continuation in held {
            continuation.resume()
        }
    }

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        try await base.list(status: status, bookId: bookId, cursor: cursor, limit: limit)
    }

    func actionDetail(id: String) async throws -> Action {
        try await base.actionDetail(id: id)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        try await base.update(id: id, content: content, status: status)
    }

    func deleteAction(id: String) async throws {
        state.withLock { $0.deleteCalls.append(id) }
        await withCheckedContinuation { continuation in
            let resumeNow = state.withLock { state in
                if state.released { return true }
                state.held.append(continuation)
                return false
            }
            if resumeNow { continuation.resume() }
        }
        try deleteResult.get()
    }

    func restoreAction(id: String) async throws -> Action {
        try await base.restoreAction(id: id)
    }
}
