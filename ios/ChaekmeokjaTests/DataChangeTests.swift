import APIClient
import Foundation
import Synchronization
import Testing

@testable import Chaekmeokja

/// 한 화면이 문장, 해보기, 책을 바꾸면(`AppModel.publish`) 그 데이터를 보이는 다른 화면이 다시 받는지.
@Suite
@MainActor
struct DataChangeTests {
    // MARK: - 문장 상세(S13)

    @Test(
        "MY-03 V69 S13을 연 뒤 해보기가 다른 화면에서 해본 것이 됨 → dataDidChange → GET /highlights/{id} 2번, 해보기 줄 isDone true, 단계 loaded"
    )
    func highlightDetailReloadsActions() async {
        let api = ReviewCardDetailAPI(detail: [
            .success(
                HighlightDetailFixtures.detail(actions: [HighlightAction(id: "act_1", content: "물 마시기", status: "todo")]
                )),
            .success(
                HighlightDetailFixtures.detail(actions: [HighlightAction(id: "act_1", content: "물 마시기", status: "done")]
                )),
        ])
        let model = HighlightDetailModel(id: "hl_1", detailAPI: api)

        await model.onAppear()
        #expect(model.actions.map(\.isDone) == [false])

        await model.dataDidChange()

        #expect(api.detailIDs == ["hl_1", "hl_1"])
        #expect(model.actions.map(\.isDone) == [true])
        #expect(model.phase == .loaded)
    }

    @Test("MY-03 V70 S13을 연 뒤 다른 화면에서 그 문장을 지움 → dataDidChange가 404 → 단계 deleted, \"지운 문장이에요\"")
    func highlightDetailBecomesDeleted() async {
        let api = ReviewCardDetailAPI(detail: [
            .success(HighlightDetailFixtures.detail()), .failure(HighlightDetailFixtures.notFound),
        ])
        let model = HighlightDetailModel(id: "hl_1", detailAPI: api)

        await model.onAppear()
        await model.dataDidChange()

        #expect(model.phase == .deleted)
        #expect(model.statusMessage == "지운 문장이에요")
    }

    @Test(
        "MY-03 V71 다시 받기가 500 → 지금 본문을 그대로 두고 단계 loaded. 대조군: 처음 들어오기 전 dataDidChange는 GET을 보내지 않는다"
    )
    func highlightDetailKeepsContentOnFailure() async {
        let api = ReviewCardDetailAPI(detail: [
            .success(HighlightDetailFixtures.detail(text: "처음 글")), .failure(HighlightDetailFixtures.serverError),
        ])
        let model = HighlightDetailModel(id: "hl_1", detailAPI: api)

        // 대조군: 아직 들어오지 않음.
        await model.dataDidChange()
        #expect(api.detailIDs.isEmpty)

        await model.onAppear()
        await model.dataDidChange()

        #expect(api.detailIDs.count == 2)
        #expect(model.phase == .loaded)
        #expect(model.detail?.text == "처음 글")
    }

    // MARK: - 해보기 상세(S18)

    @Test(
        "MY-07 V34 S18을 연 뒤 출처 문장이 다른 화면에서 고쳐짐 → dataDidChange → GET /actions/{id} 2번, 출처 카드 글이 새 글"
    )
    func actionDetailReloadsSource() async {
        let api = FakeActionsAPI(
            todo: [],
            details: [
                .success(ActionListFixtures.todo("act_1", sources: [ActionListFixtures.source(text: "옛 문장")])),
                .success(ActionListFixtures.todo("act_1", sources: [ActionListFixtures.source(text: "고친 문장")])),
            ])
        let harness = ActionDetailHarness(actionsAPI: api)

        await harness.model.onAppear()
        #expect(harness.model.sourceCards.map(\.text) == ["옛 문장"])

        await harness.model.dataDidChange()

        #expect(api.detailCalls == ["act_1", "act_1"])
        #expect(harness.model.sourceCards.map(\.text) == ["고친 문장"])
    }

    @Test("MY-07 V35 S18을 연 뒤 다른 화면에서 그 해보기를 지움 → dataDidChange가 404 → \"이 해보기를 찾지 못했어요\"")
    func actionDetailBecomesNotFound() async {
        let api = FakeActionsAPI(
            todo: [], details: [.success(ActionListFixtures.todo("act_1")), .failure(ActionDetailFixtures.notFound)])
        let harness = ActionDetailHarness(actionsAPI: api)

        await harness.model.onAppear()
        await harness.model.dataDidChange()

        #expect(harness.model.notFoundMessage == "이 해보기를 찾지 못했어요")
    }

    @Test(
        "MY-07 V36 \"해봤어요\", 고치기 저장, 지우기가 성공 → onChange(.action(id: act_1))가 1번씩. 대조군: 상태 바꾸기 실패면 부르지 않는다"
    )
    func actionDetailPublishes() async {
        var changes: [DataChange] = []
        let api = FakeActionsAPI(
            todo: [], updates: [.failure(ActionListFixtures.serverError), .success(ActionListFixtures.done("act_1"))],
            details: [.success(ActionListFixtures.todo("act_1"))])
        let model = ActionDetailModel(
            id: "act_1", actionsAPI: api, contentMaxLength: nil, openRoute: { _ in }, onDeleted: { _ in },
            onChange: { changes.append($0) })
        await model.onAppear()

        // 대조군: 실패.
        await model.toggleStatus()
        #expect(changes.isEmpty)

        await model.toggleStatus()
        #expect(changes == [.action(id: "act_1")])

        model.startEditing()
        model.editText = "새 문구"
        await model.saveEdit()
        #expect(changes == [.action(id: "act_1"), .action(id: "act_1")])

        await model.delete()
        #expect(changes == [.action(id: "act_1"), .action(id: "act_1"), .action(id: "act_1")])
    }

    // MARK: - 해보기 목록(S14)

    @Test(
        "MY-06 V35 체크와 밀어서 지우기가 성공 → onChange(.action) 2번. dataDidChange → 해볼 것 첫 쪽을 다시 받아 개수 \"해볼 것\" 1개"
    )
    func actionListPublishesAndReloads() async {
        var changes: [DataChange] = []
        let api = FakeActionsAPI(todo: [
            .success(ActionListFixtures.page(ActionListFixtures.todos(from: 1, count: 3), todo: 3, done: 0)),
            .success(ActionListFixtures.page(ActionListFixtures.todos(from: 3, count: 1), todo: 1, done: 0)),
        ])
        let harness = ActionListHarness(actionsAPI: api)
        harness.model.onChange = { changes.append($0) }

        await harness.model.appear()
        await harness.model.toggle(id: "act_1")
        await harness.model.delete(id: "act_2")
        #expect(changes == [.action(id: "act_1"), .action(id: "act_2")])

        let before = api.listCalls(.todo).count
        await harness.model.dataDidChange()

        #expect(api.listCalls(.todo).count == before + 1)
        #expect(harness.model.todoHeader == "해볼 것 1개")
    }

    @Test(
        "MY-06 V36 체크 PATCH가 도는 동안 dataDidChange → GET /actions를 보내지 않는다(개수가 두 번 옮겨지지 않게). PATCH가 끝난 뒤 개수 해볼 것 1, 해본 것 1"
    )
    func actionListSkipsReloadWhileToggling() async {
        let api = FakeActionsAPI(
            todo: [.success(ActionListFixtures.page(ActionListFixtures.todos(from: 1, count: 2), todo: 2, done: 0))],
            holdUpdates: true)
        let harness = ActionListHarness(actionsAPI: api)
        await harness.model.appear()
        let listsBefore = api.listCalls.count

        let toggling = Task { await harness.model.toggle(id: "act_1") }
        await harness.waitForUpdateCalls(1)
        await harness.model.dataDidChange()
        #expect(api.listCalls.count == listsBefore)

        api.releaseUpdates()
        await toggling.value

        #expect(harness.model.todoHeader == "해볼 것 1개")
        #expect(harness.model.doneHeader == "해본 것 1개")
    }

    // MARK: - 책 상세(S15)

    @Test(
        "LIB-04 V34 다시 받기 둘이 겹침: 먼저 시작한 GET /books/{id}(문장 5개)가 나중 것(문장 4개)보다 늦게 옴 → \"문장 4개 모두 보기\" 그대로"
    )
    func bookDetailIgnoresLateResponse() async {
        let detailAPI = HeldBookDetailAPI(
            results: [
                .success(BookDetailFixtures.book(highlightCount: 5)),
                .success(BookDetailFixtures.book(highlightCount: 5)),
                .success(BookDetailFixtures.book(highlightCount: 4)),
            ],
            holdCall: 2)
        let model = BookDetailModel(
            id: "bk_1", bookDetailAPI: detailAPI,
            highlightsAPI: FakeBookHighlightsAPI(
                .success(BookDetailFixtures.highlightPage(BookDetailFixtures.highlights(from: 1, count: 3)))),
            actionsAPI: FakeActionsAPI(
                todo: [.success(BookDetailFixtures.emptyActions)], done: [.success(BookDetailFixtures.emptyActions)]),
            openRoute: { _ in })
        await model.onAppear()

        let late = Task { await model.highlightDidChange() }
        await detailAPI.waitForCalls(2)
        await model.highlightDidChange()
        #expect(model.allHighlightsText == "문장 4개 모두 보기")

        detailAPI.release()
        await late.value

        #expect(detailAPI.callCount == 3)
        #expect(model.allHighlightsText == "문장 4개 모두 보기")
    }

    // MARK: - 내 문장(S12)

    @Test(
        "MY-01 V74 책 바뀜(.book) → GET /highlights·GET /books 다시. 대조군: 해보기 바뀜(.action)은 아무것도 보내지 않는다"
    )
    func mySentencesReloadsOnBookChange() async {
        let api = KeyedHighlightListAPI(
            fallback: .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
        let harness = MySentencesFilterHarness(highlightsAPI: api)
        await harness.model.onAppear()

        await harness.model.dataDidChange(.action(id: "act_1"))
        #expect(api.callCount == 1)
        #expect(harness.booksAPI.cursors == [nil])

        await harness.model.dataDidChange(.book(id: "bk_A"))
        #expect(api.callCount == 2)
        #expect(harness.booksAPI.cursors == [nil, nil])
    }

    @Test(
        "MY-01 V75 문장 글만 고침 → 그 줄만 고치고 GET /books만 다시(개수). 쪽수를 고침 → 같은 사진의 다른 문장도 바뀌니 GET /highlights도 다시"
    )
    func mySentencesHighlightChange() async {
        let api = KeyedHighlightListAPI(
            fallback: .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
        let harness = MySentencesFilterHarness(highlightsAPI: api)
        await harness.model.onAppear()

        await harness.model.dataDidChange(.highlight(.edited(id: "hl_2", text: "고친 글", page: 2)))
        #expect(harness.model.rows.first { $0.id == "hl_2" }?.text == "고친 글")
        #expect(api.callCount == 1)
        #expect(harness.booksAPI.cursors == [nil, nil])

        await harness.model.dataDidChange(.highlight(.edited(id: "hl_2", text: "고친 글", page: 77)))
        #expect(api.callCount == 2)
    }

    // MARK: - 복습 카드(S16)

    @Test("RVW-03 V66 카드를 연 뒤 연관 있는 문장이 고쳐짐 → dataDidChange → 연관 줄이 새 글. 그 뒤 카드 문장이 지워짐 → \"이 문장은 지워졌어요\"")
    func reviewCardReloads() async {
        let api = ReviewCardDetailAPI(
            detail: [
                .success(ReviewCardFixtures.detail()), .success(ReviewCardFixtures.detail()),
                .failure(ReviewCardFixtures.notFound),
            ],
            similar: [
                .success([SimilarHighlight(id: "hl_9", text: "옛 연관", bookId: "bk_A", bookTitle: "책", page: 1)]),
                .success([SimilarHighlight(id: "hl_9", text: "새 연관", bookId: "bk_A", bookTitle: "책", page: 1)]),
            ])
        let harness = ReviewCardHarness(api: api)
        await harness.model.load()
        #expect(harness.model.similar?.text == "옛 연관")

        await harness.model.dataDidChange()
        #expect(harness.model.similar?.text == "새 연관")

        await harness.model.dataDidChange()
        #expect(harness.model.statusMessage == "이 문장은 지워졌어요")
    }

    // MARK: - 화면 연결 (소스)

    @Test(
        "MY-01 V76 문장, 해보기, 책을 보이는 화면 7곳에 onDataChange가 1번 이상. 바꾸는 화면 4곳은 origin: changeOrigin으로 알린다. 앱 코드에 lastHighlightChange가 0번"
    )
    func viewsListenAndPublish() throws {
        let listeners = [
            "Features/HighlightDetail/HighlightDetailView.swift",
            "Features/ActionDetail/ActionDetailView.swift",
            "Features/Actions/ActionListView.swift",
            "Features/BookDetail/BookDetailView.swift",
            "Features/MySentences/MySentencesView.swift",
            "Features/ReviewCard/ReviewCardView.swift",
            "Features/Library/LibraryView.swift",
        ]
        for path in listeners {
            #expect(Self.count(of: ".onDataChange", in: try Self.source(path)) >= 1, "\(path)")
        }
        let publishers = [
            "Features/HighlightDetail/HighlightDetailView.swift",
            "Features/ActionDetail/ActionDetailView.swift",
            "Features/Actions/ActionListView.swift",
            "Features/BookDetail/BookDetailView.swift",
        ]
        for path in publishers {
            #expect(Self.count(of: "origin: changeOrigin)", in: try Self.source(path)) >= 1, "\(path)")
        }
        let appModel = try Self.source("App/AppModel.swift")
        #expect(Self.count(of: "lastHighlightChange", in: appModel) == 0)
        #expect(Self.count(of: "lastDataChange", in: appModel) >= 1)
    }

    // MARK: - 소스 읽기

    /// `ios/Chaekmeokja/` 기준 경로의 파일 글자.
    private static func source(_ path: String) throws -> String {
        let appRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
            .appendingPathComponent("Chaekmeokja")
        return try String(contentsOf: appRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}

/// `GET /books/{id}` 가짜. 넣은 결과를 차례로 돌려주고, `holdCall`번째 호출은 `release()` 전까지 멈춘다.
final class HeldBookDetailAPI: BookDetailAPI, Sendable {
    private struct State {
        var results: [Result<BookDetail, APIError>]
        var callCount = 0
        var released = false
        var held: CheckedContinuation<Void, Never>?
    }

    private let state: Mutex<State>
    private let holdCall: Int

    init(results: [Result<BookDetail, APIError>], holdCall: Int) {
        self.state = Mutex(State(results: results))
        self.holdCall = holdCall
    }

    var callCount: Int { state.withLock { $0.callCount } }

    func waitForCalls(_ count: Int) async {
        var tries = 0
        while callCount < count, tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    func release() {
        let held = state.withLock { state in
            state.released = true
            let held = state.held
            state.held = nil
            return held
        }
        held?.resume()
    }

    func bookDetail(id: String) async throws -> BookDetail {
        let (number, result) = state.withLock { state in
            state.callCount += 1
            let result = state.results.count > 1 ? state.results.removeFirst() : state.results[0]
            return (state.callCount, result)
        }
        if number == holdCall {
            await withCheckedContinuation { continuation in
                let resumeNow = state.withLock { state in
                    if state.released { return true }
                    state.held = continuation
                    return false
                }
                if resumeNow { continuation.resume() }
            }
        }
        return try result.get()
    }
}
