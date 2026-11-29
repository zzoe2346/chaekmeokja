import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 해보기 목록(S14)의 체크·지우기·펼치기가 누른 순간 바뀌고, 한 번 바뀔 때 한 번 움직이는지(SEO-212).
/// 서버 가짜(`StoreFakeActionServer`)의 처음 상태: 해볼 것 act_1·act_2·act_4, 해본 것 act_3.
@Suite
@MainActor
struct ActionListInstantTests {
    // MARK: 체크

    @Test(
        "해볼 것 체크 → PATCH 응답 전에 그 줄 체크, \"해볼 것 2개\" \"해본 것 2개\", 움직임 1번. 500 → 체크 없음, 3개·1개, 띠 \"바꾸지 못했어요. 다시 해 주세요\", 움직임 2번. 대조군: 200 → 응답 뒤에도 체크, 2개·2개, 띠 없음, 움직임 1번",
        .timeLimit(.minutes(1))
    )
    func checkShowsBeforeReplyAndRevertsOnFailure() async throws {
        let failing = StoreFakeActionServer()
        failing.scriptUpdate(.failure(StoreFixtures.serverError))
        failing.hold(.update, call: 1)
        let model = InstantFixtures.actionList(failing)
        await model.appear()
        try #require(model.todoHeader == "해볼 것 3개")
        try #require(model.todoRows.first { $0.id == "act_1" }?.isDone == false)
        let motions = MotionCounter()

        let toggle = Task { await Self.observe(motions) { await model.toggle(id: "act_1") } }
        await failing.arrival(.update, calls: 1)

        // 응답 전
        #expect(model.todoRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(model.todoHeader == "해볼 것 2개")
        #expect(model.doneHeader == "해본 것 2개")
        #expect(motions.count == 1)

        failing.release(.update, call: 1)
        await toggle.value

        #expect(failing.updateCalls == [.init(id: "act_1", content: nil, status: .done)])
        #expect(model.todoRows.first { $0.id == "act_1" }?.isDone == false)
        #expect(model.todoHeader == "해볼 것 3개")
        #expect(model.doneHeader == "해본 것 1개")
        #expect(model.bannerText == "바꾸지 못했어요. 다시 해 주세요")
        #expect(motions.count == 2)

        // 대조군: 200
        let passing = StoreFakeActionServer()
        passing.hold(.update, call: 1)
        let control = InstantFixtures.actionList(passing)
        await control.appear()
        let controlMotions = MotionCounter()

        let controlToggle = Task { await Self.observe(controlMotions) { await control.toggle(id: "act_1") } }
        await passing.arrival(.update, calls: 1)

        #expect(control.todoRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(control.todoHeader == "해볼 것 2개")
        #expect(controlMotions.count == 1)

        passing.release(.update, call: 1)
        await controlToggle.value

        #expect(passing.updateCalls == [.init(id: "act_1", content: nil, status: .done)])
        #expect(control.todoRows.first { $0.id == "act_1" }?.isDone == true)
        #expect(control.todoHeader == "해볼 것 2개")
        #expect(control.doneHeader == "해본 것 2개")
        #expect(control.bannerText == nil)
        #expect(controlMotions.count == 1)
    }

    @Test(
        "해본 것 줄 체크 풀기 → PATCH 응답 전에 체크 없음, \"해볼 것 4개\" \"해본 것 0개\". 500 → 다시 체크, 3개·1개, 띠 \"바꾸지 못했어요. 다시 해 주세요\". 대조군: 200 → 응답 뒤에도 체크 없음, 4개·0개, 띠 없음",
        .timeLimit(.minutes(1))
    )
    func uncheckDoneShowsBeforeReplyAndRevertsOnFailure() async throws {
        let failing = StoreFakeActionServer()
        failing.scriptUpdate(.failure(StoreFixtures.serverError))
        failing.hold(.update, call: 1)
        let model = InstantFixtures.actionList(failing)
        await model.appear()
        await model.expandDone()
        try #require(model.doneRows.first { $0.id == "act_3" }?.isDone == true)

        let toggle = Task { await model.toggle(id: "act_3") }
        await failing.arrival(.update, calls: 1)

        // 응답 전
        #expect(model.doneRows.first { $0.id == "act_3" }?.isDone == false)
        #expect(model.todoHeader == "해볼 것 4개")
        #expect(model.doneHeader == "해본 것 0개")

        failing.release(.update, call: 1)
        await toggle.value

        #expect(failing.updateCalls == [.init(id: "act_3", content: nil, status: .todo)])
        #expect(model.doneRows.first { $0.id == "act_3" }?.isDone == true)
        #expect(model.todoHeader == "해볼 것 3개")
        #expect(model.doneHeader == "해본 것 1개")
        #expect(model.bannerText == "바꾸지 못했어요. 다시 해 주세요")

        // 대조군: 200
        let passing = StoreFakeActionServer()
        passing.hold(.update, call: 1)
        let control = InstantFixtures.actionList(passing)
        await control.appear()
        await control.expandDone()

        let controlToggle = Task { await control.toggle(id: "act_3") }
        await passing.arrival(.update, calls: 1)

        #expect(control.doneRows.first { $0.id == "act_3" }?.isDone == false)

        passing.release(.update, call: 1)
        await controlToggle.value

        #expect(passing.updateCalls == [.init(id: "act_3", content: nil, status: .todo)])
        #expect(control.doneRows.first { $0.id == "act_3" }?.isDone == false)
        #expect(control.todoHeader == "해볼 것 4개")
        #expect(control.doneHeader == "해본 것 0개")
        #expect(control.bannerText == nil)
    }

    // MARK: 펼치기

    @Test(
        "해본 것 처음 펼침(받기 전) → 움직임 2번(펼침, 받은 줄) / 접기 → 1번 / 받은 뒤 다시 펼침, 서버가 같은 쪽을 줌 → 1번"
    )
    func expandAndCollapseMoveOncePerChange() async throws {
        let server = StoreFakeActionServer()
        let model = InstantFixtures.actionList(server)
        await model.appear()
        try #require(model.isDoneExpanded == false)

        let firstExpand = MotionCounter()
        await Self.observe(firstExpand) { await model.expandDone() }

        #expect(model.doneRows.map(\.id) == ["act_3"])
        #expect(firstExpand.count == 2)

        let collapse = MotionCounter()
        await Self.observe(collapse) { model.collapseDone() }

        #expect(model.isDoneExpanded == false)
        #expect(collapse.count == 1)

        let expandAgain = MotionCounter()
        await Self.observe(expandAgain) { await model.expandDone() }

        #expect(model.doneRows.map(\.id) == ["act_3"])
        #expect(expandAgain.count == 1)
    }

    // MARK: 밀어서 지우기

    @Test(
        "밀어서 지우기 204 → 줄 빠짐, \"해볼 것 2개\", 움직임 1번(뒤의 띠는 세지 않음). 대조군: 500 → 줄 제자리, 3개, 띠 \"지우지 못했어요. 다시 해 주세요\", 움직임 2번(빠짐, 되돌림)"
    )
    func swipeDeleteMovesOnceAndTwiceOnFailure() async throws {
        let server = StoreFakeActionServer()
        let model = InstantFixtures.actionList(server)
        await model.appear()
        try #require(model.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])
        let motions = MotionCounter()

        await Self.observe(motions) { await model.delete(id: "act_2") }

        #expect(server.deleteIDs == ["act_2"])
        #expect(model.todoRows.map(\.id) == ["act_1", "act_4"])
        #expect(model.todoHeader == "해볼 것 2개")
        #expect(motions.count == 1)

        // 대조군: 500
        let failing = StoreFakeActionServer()
        failing.scriptDelete(.failure(StoreFixtures.serverError))
        let control = InstantFixtures.actionList(failing)
        await control.appear()
        let controlMotions = MotionCounter()

        await Self.observe(controlMotions) { await control.delete(id: "act_2") }

        #expect(failing.deleteIDs == ["act_2"])
        #expect(control.todoRows.map(\.id) == ["act_1", "act_2", "act_4"])
        #expect(control.todoHeader == "해볼 것 3개")
        #expect(control.bannerText == "지우지 못했어요. 다시 해 주세요")
        #expect(controlMotions.count == 2)
    }

    @Test(
        "하나 남은 해보기를 밀어서 지우기 → DELETE 응답 전에 이미 빈 상태, 움직임 1번. 204 뒤에도 빈 상태, 움직임 1번 그대로",
        .timeLimit(.minutes(1))
    )
    func lastRowDeleteShowsEmptyInSameMotion() async throws {
        let server = StoreFakeActionServer([
            .init(action: StoreActionFixtures.todo("act_1", content: "물 한 잔 마시기", from: 1), bookId: "bk_1")
        ])
        server.hold(.delete, call: 1)
        let model = InstantFixtures.actionList(server)
        await model.appear()
        try #require(model.todoRows.map(\.id) == ["act_1"])
        try #require(model.emptyState == nil)
        let motions = MotionCounter()

        let delete = Task { await Self.observe(motions) { await model.delete(id: "act_1") } }
        await server.arrival(.delete, calls: 1)

        // 응답 전
        #expect(model.todoRows.isEmpty)
        #expect(model.emptyState != nil)
        #expect(motions.count == 1)

        server.release(.delete, call: 1)
        await delete.value

        #expect(server.deleteIDs == ["act_1"])
        #expect(model.emptyState?.title == "아직 해볼 것이 없어요")
        #expect(motions.count == 1)
    }

    // MARK: - 도우미

    /// `body` 안에서 부른 `DSMotion.perform`을 `counter`에 센다.
    private static func observe(_ counter: MotionCounter, _ body: () async -> Void) async {
        await DSMotion.$performObserver.withValue(counter.observer) {
            await body()
        }
    }
}
