import Foundation
import SwiftUI
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ReviewCardSheetTests {
    private typealias Fixtures = ReviewCardFixtures

    @Test("IOS-22 V9 openReviewCard(hl_1, rv_1) → 머리 \"오늘의 문장\", 문장은 큰따옴표로 감쌈")
    func headerIsTodaySentence() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)

        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)

        let card = try #require(app.model.reviewCard)
        #expect(card.header == "오늘의 문장")
        // 대조군: 문장은 여전히 큰따옴표로 감쌈
        #expect(card.quotedText == "\u{201C}작은 습관이 큰 차이를 만든다\u{201D}")
    }

    @Test("IOS-22 V12 밀어 닫기·X·확인 → reviewCard nil, 서재 탭. 대조군: 문장 탭에서 밀어 닫기")
    func dismissingSheetGoesToLibrary() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)

        // 아래로 밀어 닫기(바인딩 set nil)
        app.model.selectedTab = .actions
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let swiped = try #require(app.model.reviewCard)
        let binding = MainTabView.reviewCardBinding(app.model)
        #expect(binding.wrappedValue === swiped)

        binding.wrappedValue = nil

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)

        // X → 같음
        app.model.selectedTab = .actions
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let xClosed = try #require(app.model.reviewCard)

        xClosed.close()

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)

        // "확인" → 같음
        app.model.selectedTab = .actions
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let confirmed = try #require(app.model.reviewCard)

        confirmed.close()

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)

        // 대조군: 문장 탭에서 연 카드를 밀어 닫음 → 서재 탭
        app.model.selectedTab = .highlights
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let fromHighlights = try #require(app.model.reviewCard)
        let highlightsBinding = MainTabView.reviewCardBinding(app.model)
        #expect(highlightsBinding.wrappedValue === fromHighlights)

        highlightsBinding.wrappedValue = nil

        #expect(app.model.reviewCard == nil)
        #expect(app.model.selectedTab == .library)
    }

    @Test("IOS-22 V13 시트 안 연관 문장 누름 → 카드 안 스택에 S13(hl_21), 시트 그대로")
    func similarPushesInsideSheet() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(
            detailAPI: ReviewCardDetailAPI(similar: [.success(Fixtures.threeSimilar)]),
            defaults: storage.defaults,
            directory: directory.url
        )
        await app.model.start()
        try #require(app.model.state == .main)
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let card = try #require(app.model.reviewCard)
        try #require(card.similar != nil)
        try #require(card.path.isEmpty)

        card.selectSimilar()

        #expect(card.path == [HighlightRoute(highlightId: "hl_21")])
        #expect(app.model.reviewCard != nil)
        #expect(app.model.reviewCard === card)
        #expect(MainTabView.reviewCardBinding(app.model).wrappedValue === card)
    }

    @Test("IOS-22 V14 시트가 떠 있는 .main에서 loggedOut → reviewCard nil. 대조군: 그대로")
    func loggedOutClosesSheet() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        let card = try #require(app.model.reviewCard)
        try #require(MainTabView.reviewCardBinding(app.model).wrappedValue === card)

        app.model.handle(.loggedOut)

        #expect(app.model.reviewCard == nil)
        #expect(MainTabView.reviewCardBinding(app.model).wrappedValue == nil)

        // 대조군: loggedOut 없이 → 카드 그대로
        let controlStorage = TestDefaults()
        defer { controlStorage.tearDown() }
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = ReviewCardAppHarness(defaults: controlStorage.defaults, directory: controlDirectory.url)
        await control.model.start()
        try #require(control.model.state == .main)
        control.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(control.model)
        let controlCard = try #require(control.model.reviewCard)

        await ReviewCardWait.settle()

        #expect(control.model.state == .main)
        #expect(control.model.reviewCard === controlCard)
        #expect(MainTabView.reviewCardBinding(control.model).wrappedValue === controlCard)
    }
}
