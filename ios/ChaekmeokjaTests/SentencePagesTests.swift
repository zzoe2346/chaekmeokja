import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 탭 한 장씩 보기(쇼츠)와 보기 방식 고르기. 화면은 화면 모델의 이 값들로 그린다.
/// 보기 방식과 하트 수는 기기에 남으니, 테스트마다 따로 만든 `UserDefaults`를 쓴다.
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

    @Test("문장 탭을 처음 열면 → 한 장씩 보기, 메뉴 \"한 장씩\". 대조군: 한 책으로 연 것은 메뉴 없이 목록")
    func firstOpenShowsPages() async {
        let defaults = makeDefaults()
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), defaults: defaults)
        await model.onAppear()

        #expect(model.viewStyle == .page)
        #expect(model.showsPages == true)
        #expect(model.showsStyleMenu == true)
        #expect(model.styleMenuTitle == "한 장씩")

        // 대조군: 서재에서 한 책으로 연 것
        let scoped = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), bookId: "bk_A",
            defaults: makeDefaults())
        await scoped.onAppear()
        #expect(scoped.showsPages == false)
        #expect(scoped.showsStyleMenu == false)
    }

    @Test("보기를 목록으로, 순서를 섞어서로 바꾸고 다시 열면 → 목록, 섞어서, 메뉴 \"목록, 섞어서\". 대조군: 다른 기기 저장소면 한 장씩")
    func choiceIsRemembered() async {
        let defaults = makeDefaults()
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), defaults: defaults)
        await model.onAppear()

        model.setViewStyle(.list)
        model.setShuffled(true)
        #expect(model.showsPages == false)

        let reopened = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))), defaults: defaults)
        #expect(reopened.viewStyle == .list)
        #expect(reopened.isShuffled == true)
        #expect(reopened.styleMenuTitle == "목록, 섞어서")

        // 대조군
        let other = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        #expect(other.viewStyle == .page)
        #expect(other.isShuffled == false)
    }

    @Test("한 장씩 보기에서 돋보기를 누르면 → 목록으로 바뀌고 한 장씩 보기 꺼짐. 대조군: 검색어가 있으면 한 장씩이어도 목록")
    func searchOpensList() async {
        let model = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        await model.onAppear()

        model.openSearch()

        #expect(model.viewStyle == .list)
        #expect(model.showsPages == false)

        // 대조군: 한 장씩인 채로 검색어를 넣음
        let typed = makeModel(
            .success(MySentencesFixtures.page(MySentencesFixtures.highlights(from: 1, count: 3))),
            defaults: makeDefaults())
        await typed.onAppear()
        #expect(typed.showsPages == true)
        typed.updateSearchText("습관")
        #expect(typed.viewStyle == .page)
        #expect(typed.showsPages == false)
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

    @Test("목록 줄에 한 줄 감상 \"  같은 방향  \"과 책·쪽수가 오면 → 장의 감상 \"같은 방향\", 책 제목, \"1쪽  …\". 대조군: 빈 감상은 nil, 쪽수 없으면 날짜만")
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
        #expect(first.pageMetaText.hasPrefix("1쪽  "))
        #expect(first.pageMetaText == "1쪽  \(first.dateText)")

        // 대조군
        let second = try #require(model.rows.first { $0.id == "hl_2" })
        #expect(second.feelingNote == nil)
        #expect(second.pageMetaText == second.dateText)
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
