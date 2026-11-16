import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ReviewCardTests {
    private typealias Fixtures = ReviewCardFixtures

    @Test(
        "RVW-03 V39 openReviewCard(hl_1, rv_1) → GET /highlights/hl_1·/similar 각 1번, 문장이 큰따옴표로 감싸짐, 출처 \"[책 제목] 132쪽\" / \"3일 전에 먹음\"(고정 시계)"
    )
    func opensCardAndShowsSentenceSourceAndDay() async throws {
        // 앱 모델로 열기: 그 id로 상세와 연관을 한 번씩 부른다.
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)

        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")

        let opened = try #require(app.model.reviewCard)
        #expect(opened.highlightId == "hl_1")
        #expect(opened.reviewId == "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        #expect(app.detailAPI.detailIDs == ["hl_1"])
        #expect(app.detailAPI.similarIDs == ["hl_1"])
        #expect(opened.phase == .loaded)
        #expect(opened.quotedText == "\u{201C}작은 습관이 큰 차이를 만든다\u{201D}")
        #expect(opened.sourceLine == "[책 제목] 132쪽" || opened.sourceLine == "[책 제목], 132쪽")

        // 고정 시계(2026-11-08 10:00 Asia/Seoul)로 연 카드: 2026-11-05에 먹음
        let api = ReviewCardDetailAPI()
        let harness = ReviewCardHarness(api: api)

        await harness.model.load()

        #expect(api.detailIDs == ["hl_1"])
        #expect(api.similarIDs == ["hl_1"])
        let model = harness.model
        #expect(model.phase == .loaded)
        #expect(model.quotedText == "“작은 습관이 큰 차이를 만든다”")
        #expect(model.sourceLine == "[책 제목] 132쪽" || model.sourceLine == "[책 제목], 132쪽")
        #expect(model.eatenLine == "3일 전에 먹음" || model.eatenLine == "3일 전")
        #expect(model.statusMessage == nil)
    }

    @Test("RVW-03 V40 먹은 날: 같은 날 → \"오늘 먹음\", 하루 전 → \"어제 먹음\", 2025-12-31 → \"2025년 12월 31일에 먹음\"")
    func eatenLineFollowsRelativeDay() async throws {
        let cases: [(String, String, String)] = [
            ("2026-11-08T08:00:00+09:00", "오늘 먹음", "오늘"),
            ("2026-11-07T10:00:00+09:00", "어제 먹음", "어제"),
            ("2025-12-31T12:00:00+09:00", "2025년 12월 31일에 먹음", "2025년 12월 31일"),
        ]
        for (savedAt, expected, renamed) in cases {
            let api = ReviewCardDetailAPI(detail: [.success(Fixtures.detail(savedAt: Fixtures.date(savedAt)))])
            let harness = ReviewCardHarness(api: api)

            await harness.model.load()

            #expect(harness.model.phase == .loaded)
            #expect(harness.model.eatenLine == expected || harness.model.eatenLine == renamed)
        }
    }

    @Test("RVW-03 V41 similar 3개 → 연관 1개(첫 번째)만 / [] → 영역 없음 / 500 → 영역 없음, 카드는 보임")
    func showsOnlyFirstSimilar() async throws {
        // 3개 → 첫 번째만
        let three = ReviewCardHarness(api: ReviewCardDetailAPI(similar: [.success(Fixtures.threeSimilar)]))

        await three.model.load()

        #expect(three.model.phase == .loaded)
        let row = try #require(three.model.similar)
        #expect(row.id == "hl_21")
        #expect(row.text == "첫 번째 연관 문장")

        // [] → 영역 없음
        let empty = ReviewCardHarness(api: ReviewCardDetailAPI(similar: [.success([])]))

        await empty.model.load()

        #expect(empty.model.phase == .loaded)
        #expect(empty.model.similar == nil)
        #expect(empty.model.quotedText == "“작은 습관이 큰 차이를 만든다”")

        // 500 → 영역 없음, 카드는 보임
        let failed = ReviewCardHarness(api: ReviewCardDetailAPI(similar: [.failure(Fixtures.serverError)]))

        await failed.model.load()

        #expect(failed.model.phase == .loaded)
        #expect(failed.model.similar == nil)
        #expect(failed.model.quotedText == "“작은 습관이 큰 차이를 만든다”")
        #expect(failed.model.sourceLine == "[책 제목] 132쪽" || failed.model.sourceLine == "[책 제목], 132쪽")
        #expect(failed.model.statusMessage == nil)
    }

    @Test(
        "RVW-03 V42 연관 문장 누름 → 카드 안 스택에 S13 / \"확인\" → reviewCard nil, selectedTab 서재 / 문장 탭에서 연 카드의 닫기 → 같음"
    )
    func similarPushesDetailAndCloseGoesToLibrary() async throws {
        // 연관 문장 누름 → 카드 안 스택에 그 문장의 S13
        let harness = ReviewCardHarness(api: ReviewCardDetailAPI(similar: [.success(Fixtures.threeSimilar)]))
        await harness.model.load()
        try #require(harness.model.similar != nil)
        try #require(harness.model.path.isEmpty)

        harness.model.selectSimilar()

        #expect(harness.model.path == [HighlightRoute(highlightId: "hl_21")])
        #expect(harness.closes.closeCount == 0)

        // "확인"(해보기 탭에 있을 때 온 카드) → 카드 닫힘, 서재 탭
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)
        app.model.selectedTab = .actions
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let confirmed = try #require(app.model.reviewCard)

        confirmed.close()

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)

        // 문장 탭에서 연 카드의 닫기 → 같음
        app.model.selectedTab = .highlights
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let closed = try #require(app.model.reviewCard)

        closed.close()

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)
    }

    @Test("RVW-03 V43 상세 404 → \"이 문장은 지워졌어요\"와 확인 / 500 → \"문장을 불러오지 못했어요\", 다시 해 보기에 200 → 카드")
    func showsDeletedAndRetriesFailure() async throws {
        // 404 → 지워짐, "확인"으로 닫힘
        let deleted = ReviewCardHarness(api: ReviewCardDetailAPI(detail: [.failure(Fixtures.notFound)]))

        await deleted.model.load()

        #expect(deleted.model.phase == .deleted)
        #expect(deleted.model.statusMessage == "이 문장은 지워졌어요")
        #expect(deleted.model.quotedText == nil)

        deleted.model.close()

        #expect(deleted.closes.closeCount == 1)

        // 500 → 불러오지 못함, 다시 해 보기에 200 → 카드
        let api = ReviewCardDetailAPI(detail: [.failure(Fixtures.serverError), .success(Fixtures.detail())])
        let failed = ReviewCardHarness(api: api)

        await failed.model.load()

        #expect(failed.model.phase == .failed)
        #expect(failed.model.statusMessage == "문장을 불러오지 못했어요")
        #expect(failed.model.quotedText == nil)

        await failed.model.retry()

        #expect(api.detailIDs == ["hl_1", "hl_1"])
        #expect(failed.model.phase == .loaded)
        #expect(failed.model.statusMessage == nil)
        #expect(failed.model.quotedText == "“작은 습관이 큰 차이를 만든다”")
        #expect(failed.model.sourceLine == "[책 제목] 132쪽" || failed.model.sourceLine == "[책 제목], 132쪽")
        #expect(failed.model.eatenLine == "3일 전에 먹음" || failed.model.eatenLine == "3일 전")
    }
}
