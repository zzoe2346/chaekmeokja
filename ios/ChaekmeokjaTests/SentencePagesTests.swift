import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 탭 쇼츠와 모아 보기(목록 시트). 화면은 화면 모델의 이 값들로 그린다.
/// 섞기와 하트 수는 기기에 남으니, 테스트마다 따로 만든 `UserDefaults`를 쓴다.
@Suite
@MainActor
struct SentencePagesTests {
    private func makeDefaults() -> UserDefaults {
        let name = "SentencePagesTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private func makeModel(
        _ first: Result<HighlightPage, APIError>, _ second: Result<HighlightPage, APIError>? = nil,
        bookId: String? = nil, defaults: UserDefaults, seed: UInt64 = 42
    ) -> MySentencesModel {
        let api = second.map { FakeHighlightListAPI(holdCursor: nil, first, $0) } ?? FakeHighlightListAPI(first)
        let now = MySentencesFixtures.now
        return MySentencesModel(
            store: DataStore(
                highlightsAPI: api, allBooksAPI: FakeAllBooksAPI(.success(MySentencesFixtures.books))),
            bookId: bookId,
            now: { now },
            timeZone: MySentencesFixtures.seoul,
            preferences: defaults,
            shuffleSeed: seed
        )
    }

    @Test("문장 탭을 열면 → 불러오는 중에는 쇼츠 아님, 받으면 쇼츠, 순서 메뉴 \"최근 순\". 대조군: 한 책으로 연 것은 목록, 순서 메뉴 없음")
    func tabOpensShorts() async {
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        #expect(model.showsShorts == false)
        await model.onAppear()

        #expect(model.showsShorts == true)
        #expect(model.showsOrderMenu == true)
        #expect(model.orderMenuTitle == "최근 순")

        // 대조군: 서재에서 한 책으로 연 것
        let scoped = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), bookId: "bk_A",
            defaults: makeDefaults())
        await scoped.onAppear()
        #expect(scoped.showsShorts == false)
        #expect(scoped.showsOrderMenu == false)
    }

    @Test("섞어서로 바꾼 뒤 다시 열면 → 섞어서가 남음, 메뉴 \"섞어서\". 대조군: 다른 기기 저장소면 최근 순")
    func orderIsRemembered() async {
        let defaults = makeDefaults()
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), defaults: defaults)
        await model.onAppear()

        model.setShuffled(true)

        let reopened = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), defaults: defaults)
        #expect(reopened.isShuffled == true)
        #expect(reopened.orderMenuTitle == "섞어서")

        // 대조군
        let other = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        #expect(other.isShuffled == false)
        #expect(other.orderMenuTitle == "최근 순")
    }

    @Test("모아 보기에서 \"습관\"을 넣고 시트를 닫으면 → 검색어 빔. 대조군: 닫지 않으면 \"습관\" 그대로")
    func closeSearchClearsQuery() async {
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        await model.onAppear()

        model.updateSearchText("습관")
        #expect(model.searchText == "습관")

        model.closeSearch()
        #expect(model.searchText == "")
    }

    @Test("섞어서 보기로 20개를 본 뒤 다음 쪽 5개를 받으면 → 앞 20개 순서 그대로, 뒤에 새 5개. 대조군: 최근 순은 hl_1부터 차례")
    func shuffleKeepsSeenOrder() async throws {
        let first = MySentencesFixtures.highlights(from: 1, count: 20)
        let second = MySentencesFixtures.highlights(from: 21, count: 5)
        let model = makeModel(
            .success(MySentencesFixtures.page(first, nextCursor: "c1")),
            .success(MySentencesFixtures.page(second, nextCursor: nil)),
            defaults: makeDefaults())
        await model.onAppear()

        // 대조군: 최근 순
        #expect(model.displayedRows.map(\.id) == (1...20).map { "hl_\($0)" })

        model.setShuffled(true)
        let shuffled = model.displayedRows.map(\.id)
        #expect(Set(shuffled) == Set((1...20).map { "hl_\($0)" }))
        #expect(shuffled != (1...20).map { "hl_\($0)" })
        #expect(model.displayedRows.map(\.id) == shuffled)

        let last = try #require(model.rows.last?.id)
        await model.rowDidAppear(id: last)

        let after = model.displayedRows.map(\.id)
        #expect(after.count == 25)
        #expect(Array(after.prefix(20)) == shuffled)
        #expect(Set(after.suffix(5)) == Set((21...25).map { "hl_\($0)" }))
    }

    @Test(
        "목록 줄에 한 줄 감상 \"  같은 방향  \"과 책·쪽수가 오면 → 장과 목록의 감상 \"같은 방향\", 출처 \"아주 작은 습관의 힘, 1쪽\". 대조군: 빈 감상은 nil, 쪽수 없으면 책 제목만"
    )
    func rowCarriesNoteAndBook() async throws {
        var noted = MySentencesFixtures.highlights(from: 1, count: 1)[0]
        noted.feelingNote = "  같은 방향  "
        var blank = MySentencesFixtures.highlights(from: 2, count: 1)[0]
        blank.feelingNote = "   "
        blank.page = nil
        let model = makeModel(
            .success(MySentencesFixtures.page([noted, blank])), defaults: makeDefaults())
        await model.onAppear()

        let first = try #require(model.rows.first { $0.id == "hl_1" })
        #expect(first.feelingNote == "같은 방향")
        #expect(first.bookTitle == "아주 작은 습관의 힘")
        #expect(first.sourceText == "아주 작은 습관의 힘, 1쪽")

        // 대조군
        let second = try #require(model.rows.first { $0.id == "hl_2" })
        #expect(second.feelingNote == nil)
        #expect(second.sourceText == second.bookTitle)
    }

    @Test("한 장씩 보기 문장 글자 수 30·31·60·61·100·101·160·161·240·241자 → 28·25·25·22·22·20·20·18·18·16pt")
    func sentenceSizeByLength() {
        let table: [(Int, CGFloat)] = [
            (30, 28), (31, 25), (60, 25), (61, 22), (100, 22), (101, 20), (160, 20), (161, 18), (240, 18), (241, 16),
        ]
        for (length, size) in table {
            #expect(PageSentenceSize.size(forLength: length) == size)
        }
    }

    @Test("한 문장에 하트를 세 번 누르고 다시 열면 → 3. 대조군: 누르지 않은 문장은 0, 다른 기기 저장소는 0")
    func likesAreKeptOnDevice() {
        let defaults = makeDefaults()
        let likes = SentenceLikes(defaults: defaults)

        likes.like("hl_1")
        likes.like("hl_1")
        likes.like("hl_1")

        #expect(likes.count("hl_1") == 3)
        #expect(SentenceLikes(defaults: defaults).count("hl_1") == 3)
        // 대조군
        #expect(likes.count("hl_2") == 0)
        #expect(SentenceLikes(defaults: makeDefaults()).count("hl_1") == 0)
    }
}
