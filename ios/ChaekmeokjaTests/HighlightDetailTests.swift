import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct HighlightDetailTests {
    private typealias Fixtures = HighlightDetailFixtures

    @Test(
        "MY-03 V15 S12 줄 누름 → 그 id로 GET /highlights/{id}·/similar 각 1번. 상세의 문장·제목·\"132쪽, 10월 24일에 먹음\"(고정 시계 2026-11-08, Asia/Seoul) / page null → \"10월 24일에 먹음\" / savedAt 2025년 → \"2025년 10월 24일에 먹음\""
    )
    func opensFromListAndShowsDateLine() async throws {
        let list = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
        )
        await list.model.onAppear()

        list.model.openHighlight(id: "hl_2")

        #expect(list.model.path == [HighlightRoute(highlightId: "hl_2")])
        let route = try #require(list.model.path.last)

        let api = FakeHighlightDetailAPI(
            detail: .success(Fixtures.detail(id: "hl_2", text: "작은 습관이 큰 차이를 만든다", page: 132))
        )
        let harness = HighlightDetailHarness(id: route.highlightId, api: api)

        await harness.model.onAppear()

        #expect(api.detailIDs == ["hl_2"])
        #expect(api.similarIDs == ["hl_2"])
        let model = harness.model
        #expect(model.id == "hl_2")
        #expect(model.phase == .loaded)
        #expect(model.statusMessage == nil)
        #expect(model.detail?.text == "작은 습관이 큰 차이를 만든다")
        #expect(model.bookTitle == "아주 작은 습관의 힘")
        #expect(model.dateLine == "132쪽, 10월 24일에 먹음")

        // page null → 쪽수 없이
        let noPage = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(page: nil)))
        )
        await noPage.model.onAppear()
        #expect(noPage.model.dateLine == "10월 24일에 먹음")

        // 해가 다름 → 해를 붙임
        let lastYear = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(
                detail: .success(
                    Fixtures.detail(page: nil, savedAt: MySentencesFixtures.date("2025-10-24T03:00:00Z"))))
        )
        await lastYear.model.onAppear()
        #expect(lastYear.model.dateLine == "2025년 10월 24일에 먹음")
    }

    @Test("MY-03 V16 actions todo 1·done 1 → 해보기 칸 2줄, done 줄만 체크 표시 / actions [] → 칸 없음")
    func showsActionsWithDoneMark() async throws {
        let actions = [
            HighlightAction(id: "act_1", content: "오늘 2분만 읽기", status: "todo"),
            HighlightAction(id: "act_2", content: "책상 위를 비우기", status: "done"),
        ]
        let harness = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(actions: actions)))
        )

        await harness.model.onAppear()

        let rows = harness.model.actions
        try #require(rows.count == 2)
        #expect(rows.map(\.id) == ["act_1", "act_2"])
        #expect(rows.map(\.content) == ["오늘 2분만 읽기", "책상 위를 비우기"])
        #expect(rows.map(\.isDone) == [false, true])

        // actions [] → 칸 없음
        let empty = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(actions: [])))
        )
        await empty.model.onAppear()
        #expect(empty.model.phase == .loaded)
        #expect(empty.model.actions.isEmpty)
    }

    @Test("MY-03 V68 onSelectAction nil → 해보기 줄 누를 수 없음 / 받는 클로저를 줌 → 줄을 누르면 그 해보기 id로 1번")
    func selectsActionOnlyWithHandler() async throws {
        let actions = [
            HighlightAction(id: "act_1", content: "오늘 2분만 읽기", status: "todo"),
            HighlightAction(id: "act_2", content: "책상 위를 비우기", status: "done"),
        ]

        // onSelectAction nil → 누를 수 없음
        let withoutHandler = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(actions: actions)))
        )
        await withoutHandler.model.onAppear()
        #expect(withoutHandler.model.actions.count == 2)
        #expect(withoutHandler.model.canSelectAction == false)
        withoutHandler.model.selectAction(id: "act_2")

        // 받는 클로저 → 누른 해보기 id로 1번
        let recorder = DetailCallRecorder()
        let withHandler = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(actions: actions))),
            onSelectAction: { id in recorder.actionIDs.append(id) }
        )
        await withHandler.model.onAppear()
        #expect(withHandler.model.canSelectAction == true)
        #expect(recorder.actionIDs.isEmpty)

        withHandler.model.selectAction(id: "act_2")

        #expect(recorder.actionIDs == ["act_2"])
    }

    @Test("MY-03 V17 photoId 있음 → \"원본\"과 쪽수 고치기 메뉴 있음 / photoId null → \"원본\" 없음, 메뉴에 \"문장 지우기\"만")
    func photoDecidesOriginalAndMenu() async throws {
        let withPhoto = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(photoId: "ph_1")))
        )
        await withPhoto.model.onAppear()
        #expect(withPhoto.model.hasPhoto == true)
        #expect(withPhoto.model.menuItems == [.changePage, .delete])

        let withoutPhoto = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail(photoId: nil)))
        )
        await withoutPhoto.model.onAppear()
        #expect(withoutPhoto.model.phase == .loaded)
        #expect(withoutPhoto.model.hasPhoto == false)
        #expect(withoutPhoto.model.menuItems == [.delete])
    }

    @Test(
        "MY-03 V18 상세 404 → \"지운 문장이에요\" / 500 → \"문장을 불러오지 못했어요\". 대조군: similar만 500 → 상세는 보이고 연관 영역 없음"
    )
    func detailFailuresAndSimilarOnlyFailure() async throws {
        let deleted = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .failure(Fixtures.notFound))
        )
        await deleted.model.onAppear()
        #expect(deleted.model.phase == .deleted)
        #expect(deleted.model.statusMessage == "지운 문장이에요")

        let failed = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .failure(Fixtures.serverError))
        )
        await failed.model.onAppear()
        #expect(failed.model.phase == .failed)
        #expect(failed.model.statusMessage == "문장을 불러오지 못했어요")

        // 대조군: similar만 500 → 상세는 보이고 연관 영역 없음
        let similarFailed = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(
                detail: .success(Fixtures.detail(text: "작은 습관이 큰 차이를 만든다")),
                similar: .failure(Fixtures.serverError)
            )
        )
        await similarFailed.model.onAppear()
        #expect(similarFailed.model.phase == .loaded)
        #expect(similarFailed.model.statusMessage == nil)
        #expect(similarFailed.model.detail?.text == "작은 습관이 큰 차이를 만든다")
        #expect(similarFailed.model.similar.isEmpty)
    }

    @Test("MY-03 V19 서재 \"최근에 먹은 문장\" 줄 누름 → 서재 스택에 그 id의 S13")
    func libraryRecentHighlightOpensDetail() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await library.model.onAppear()
        #expect(library.model.recentHighlights.map(\.id) == ["hl_9", "hl_8"])
        #expect(library.model.path.isEmpty)

        library.model.openRecentHighlight(id: "hl_8")

        #expect(library.model.path == [HighlightRoute(highlightId: "hl_8")])
    }

    @Test("MY-04 V61 items 4개 → 화면 3개(앞 3개). 대조군: 3개 → 3개")
    func showsAtMostThreeSimilar() async throws {
        let four = (1...4).map { (number: Int) in
            Fixtures.similar("hl_2\(number)", bookId: "bk_A", bookTitle: "아주 작은 습관의 힘", page: number)
        }
        let harness = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail()), similar: .success(four))
        )
        await harness.model.onAppear()
        #expect(harness.model.similar.map(\.id) == ["hl_21", "hl_22", "hl_23"])

        // 대조군: 3개 → 3개
        let three = Array(four.prefix(3))
        let control = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail()), similar: .success(three))
        )
        await control.model.onAppear()
        #expect(control.model.similar.map(\.id) == ["hl_21", "hl_22", "hl_23"])
    }

    @Test(
        "MY-04 V24 items 3개(하나는 같은 책 171쪽, 하나는 다른 책 48쪽, 하나는 다른 책 쪽수 없음) → 순서대로 \"같은 책, 171쪽\", \"[다른 책 제목], 48쪽\", \"[다른 책 제목]\" / items [] → 영역 없음"
    )
    func similarSources() async throws {
        let items = [
            Fixtures.similar("hl_21", bookId: "bk_A", bookTitle: "아주 작은 습관의 힘", page: 171),
            Fixtures.similar("hl_22", bookId: "bk_B", bookTitle: "데미안", page: 48),
            Fixtures.similar("hl_23", bookId: "bk_C", bookTitle: "어린 왕자", page: nil),
        ]
        let harness = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(
                detail: .success(Fixtures.detail(book: Fixtures.bookA)),
                similar: .success(items)
            )
        )
        await harness.model.onAppear()

        let rows = harness.model.similar
        try #require(rows.count == 3)
        #expect(rows.map(\.id) == ["hl_21", "hl_22", "hl_23"])
        #expect(rows.map(\.text) == ["연관 문장 hl_21", "연관 문장 hl_22", "연관 문장 hl_23"])
        #expect(rows.map(\.source) == ["같은 책, 171쪽", "데미안, 48쪽", "어린 왕자"])

        // items [] → 영역 없음
        let empty = HighlightDetailHarness(
            api: FakeHighlightDetailAPI(detail: .success(Fixtures.detail()), similar: .success([]))
        )
        await empty.model.onAppear()
        #expect(empty.model.phase == .loaded)
        #expect(empty.model.similar.isEmpty)
    }

    @Test("MY-04 V25 연관 문장 누름 → 스택에 그 id의 S13이 하나 더 쌓임, 그 id로 GET /highlights/{id} 1번")
    func selectingSimilarPushesAnotherDetail() async throws {
        let list = MySentencesHarness(
            highlightsAPI: FakeHighlightListAPI(
                .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))))
        )
        await list.model.onAppear()
        list.model.openHighlight(id: "hl_1")
        #expect(list.model.path == [HighlightRoute(highlightId: "hl_1")])

        let api = FakeHighlightDetailAPI(
            detail: .success(Fixtures.detail(id: "hl_1")),
            similar: .success([
                Fixtures.similar("hl_21", bookId: "bk_B", bookTitle: "데미안", page: 48)
            ])
        )
        let recorder = DetailCallRecorder()
        let listModel = list.model
        let first = HighlightDetailHarness(
            id: "hl_1",
            api: api,
            openHighlight: { route in
                recorder.routes.append(route)
                listModel.path.append(route)
            }
        )
        await first.model.onAppear()
        #expect(api.detailIDs == ["hl_1"])

        first.model.selectSimilar(id: "hl_21")

        #expect(recorder.routes == [HighlightRoute(highlightId: "hl_21")])
        #expect(
            list.model.path == [HighlightRoute(highlightId: "hl_1"), HighlightRoute(highlightId: "hl_21")]
        )

        let route = try #require(list.model.path.last)
        let second = HighlightDetailHarness(id: route.highlightId, api: api)
        await second.model.onAppear()

        #expect(api.detailIDs == ["hl_1", "hl_21"])
        #expect(second.model.id == "hl_21")
    }
}
