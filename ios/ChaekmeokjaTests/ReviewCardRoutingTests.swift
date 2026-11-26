import APIClient
import Foundation
import Testing
import UserNotifications

@testable import Chaekmeokja

@Suite
@MainActor
struct ReviewCardRoutingTests {
    private typealias Fixtures = ReviewCardFixtures

    @Test(
        "RVW-04 V44 서재 오늘의 복습 카드 누름 → reviewCard의 highlightId가 todayReview.highlight.id, reviewId가 todayReview.reviewId"
    )
    func libraryTodayReviewOpensCard() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(
            detailAPI: ReviewCardDetailAPI(detail: [.success(Fixtures.detail(id: "hl_9"))]),
            defaults: storage.defaults,
            directory: directory.url
        )
        await app.model.start()
        try #require(app.model.state == .main)
        let todayReview = Library.TodayReview(
            reviewId: "rv_7",
            highlight: Library.ReviewHighlight(
                id: "hl_9",
                text: "작은 습관이 큰 차이를 만든다",
                bookTitle: "[책 제목]",
                page: 132,
                savedAt: Fixtures.date("2026-11-05T01:00:00Z")
            )
        )
        let appModel = app.model
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full(todayReview: todayReview))),
            cache: LibraryCache(directory: directory.url),
            userID: LibraryFixtures.userA,
            openReviewCard: { highlightId, reviewId in
                appModel.openReviewCard(highlightId: highlightId, reviewId: reviewId)
            },
            store: appModel.dataStore
        )
        await library.onAppear()
        try #require(library.todayReview == todayReview)
        try #require(app.model.reviewCard == nil)

        library.openTodayReview()

        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_9")
        #expect(card.reviewId == "rv_7")
        await ReviewCardWait.cardLoaded(app.model)
        #expect(app.detailAPI.detailIDs == ["hl_9"])
    }

    @Test("RVW-03 V45 카드가 떠 있을 때 openReviewCard(hl_2) → 카드가 hl_2를 부르고 보임")
    func openingAgainReplacesCard() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(
            detailAPI: ReviewCardDetailAPI(detail: [
                .success(Fixtures.detail(id: "hl_1")),
                .success(Fixtures.detail(id: "hl_2", text: "새는 알에서 나오려고 투쟁한다")),
            ]),
            defaults: storage.defaults,
            directory: directory.url
        )
        await app.model.start()
        try #require(app.model.state == .main)
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        try #require(app.model.reviewCard?.highlightId == "hl_1")
        try #require(app.model.reviewCard?.quotedText == "“작은 습관이 큰 차이를 만든다”")

        app.model.openReviewCard(highlightId: "hl_2", reviewId: nil)

        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_2")
        #expect(card.reviewId == nil)
        await ReviewCardWait.until { app.model.reviewCard?.quotedText == "“새는 알에서 나오려고 투쟁한다”" }
        #expect(app.detailAPI.detailIDs == ["hl_1", "hl_2"])
        #expect(app.model.reviewCard?.phase == .loaded)
        #expect(app.model.reviewCard?.quotedText == "“새는 알에서 나오려고 투쟁한다”")
    }

    @Test(
        "RVW-03 V46 .main에서 userInfo { highlightId: \"hl_1\", reviewId: \"rv_1\" } 누름 → reviewCard hl_1·rv_1 / { highlightId: \"abc\" } → reviewCard nil / highlightId 없음 → nil / { highlightId: \"hl_1\", reviewId: 5 } → hl_1, reviewId nil"
    )
    func notificationTapOpensOnlyValidIDs() async throws {
        let cases: [([AnyHashable: Any], (String, String?)?)] = [
            (["highlightId": "hl_1", "reviewId": "rv_1"], ("hl_1", "rv_1")),
            (["highlightId": "abc"], nil),
            (["reviewId": "rv_1"], nil),
            (["highlightId": "hl_1", "reviewId": 5], ("hl_1", nil)),
        ]
        for (userInfo, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            let directory = TestDirectory()
            defer { directory.tearDown() }
            let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
            await app.model.start()
            try #require(app.model.state == .main)

            app.model.handleNotificationTap(userInfo: userInfo)

            if let expected {
                let card = try #require(app.model.reviewCard)
                #expect(card.highlightId == expected.0)
                #expect(card.reviewId == expected.1)
            } else {
                #expect(app.model.reviewCard == nil)
                await ReviewCardWait.settle()
                #expect(app.detailAPI.detailIDs.isEmpty)
            }
        }
    }

    @Test("RVW-03 V47 시작 분기 중(.main 전)에 누름 → 바로 열지 않음, .main이 됨 → reviewCard hl_1, GET /highlights/hl_1 1번")
    func tapDuringLaunchOpensAfterMain() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        try #require(app.model.state == .launching)

        app.model.handleNotificationTap(userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])

        #expect(app.model.reviewCard == nil)
        #expect(app.model.pendingReviewCard?.highlightId == "hl_1")
        #expect(app.model.pendingReviewCard?.reviewId == "rv_1")
        #expect(app.detailAPI.detailIDs.isEmpty)

        await app.model.start()

        #expect(app.model.state == .main)
        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_1")
        #expect(card.reviewId == "rv_1")
        #expect(app.model.pendingReviewCard == nil)
        await ReviewCardWait.cardLoaded(app.model)
        await ReviewCardWait.settle()
        #expect(app.detailAPI.detailIDs == ["hl_1"])
    }

    @Test(
        "RVW-03 V48 시작 분기 중에 누름 → .signIn이 됨 → 그 뒤 로그인해 .main → reviewCard nil, GET /highlights/hl_1 0번 / .main 전 AuthEvent.loggedOut → 같음. 대조군: .signIn 없이 .main → 열림(V47)"
    )
    func pendingTapIsDroppedOnSignInOrLoggedOut() async throws {
        // 시작 분기 중 누름 → .signIn → 로그인해 .main
        let signInStorage = TestDefaults()
        defer { signInStorage.tearDown() }
        let signInDirectory = TestDirectory()
        defer { signInDirectory.tearDown() }
        let viaSignIn = ReviewCardAppHarness(
            tokens: nil,
            defaults: signInStorage.defaults,
            directory: signInDirectory.url
        )
        viaSignIn.model.handleNotificationTap(userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])
        try #require(viaSignIn.model.reviewCard == nil)

        await viaSignIn.model.start()

        #expect(viaSignIn.model.state == .signIn)
        #expect(viaSignIn.model.pendingReviewCard == nil)
        #expect(viaSignIn.model.reviewCard == nil)

        try await viaSignIn.model.signIn()

        #expect(viaSignIn.model.state == .main)
        #expect(viaSignIn.model.reviewCard == nil)
        await ReviewCardWait.settle()
        #expect(viaSignIn.model.reviewCard == nil)
        #expect(viaSignIn.detailAPI.detailIDs.isEmpty)

        // .main 전 AuthEvent.loggedOut → 같음
        let loggedOutStorage = TestDefaults()
        defer { loggedOutStorage.tearDown() }
        let loggedOutDirectory = TestDirectory()
        defer { loggedOutDirectory.tearDown() }
        let viaLoggedOut = ReviewCardAppHarness(
            tokens: nil,
            defaults: loggedOutStorage.defaults,
            directory: loggedOutDirectory.url
        )
        viaLoggedOut.model.handleNotificationTap(userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])
        try #require(viaLoggedOut.model.state == .launching)

        viaLoggedOut.model.handle(.loggedOut)

        #expect(viaLoggedOut.model.pendingReviewCard == nil)
        #expect(viaLoggedOut.model.reviewCard == nil)

        try await viaLoggedOut.model.signIn()

        #expect(viaLoggedOut.model.state == .main)
        #expect(viaLoggedOut.model.reviewCard == nil)
        await ReviewCardWait.settle()
        #expect(viaLoggedOut.model.reviewCard == nil)
        #expect(viaLoggedOut.detailAPI.detailIDs.isEmpty)

        // 대조군: .signIn 없이 .main → 열림
        let controlStorage = TestDefaults()
        defer { controlStorage.tearDown() }
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = ReviewCardAppHarness(defaults: controlStorage.defaults, directory: controlDirectory.url)
        control.model.handleNotificationTap(userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])

        await control.model.start()

        #expect(control.model.state == .main)
        #expect(control.model.reviewCard?.highlightId == "hl_1")
        await ReviewCardWait.cardLoaded(control.model)
        #expect(control.detailAPI.detailIDs == ["hl_1"])
    }

    @Test(
        "RVW-03 V65 카드(hl_1)가 떠 있는 .main에서 AuthEvent.loggedOut → reviewCard nil, 다시 로그인해 .main → 카드 없음, GET /highlights/hl_1 0번 더. 대조군: loggedOut 없이 → 카드 그대로"
    )
    func loggedOutClosesOpenCard() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(tokens: nil, defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .signIn)
        try await app.model.signIn()
        try #require(app.model.state == .main)
        app.model.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        try #require(app.model.reviewCard?.highlightId == "hl_1")
        try #require(app.detailAPI.detailIDs == ["hl_1"])

        app.model.handle(.loggedOut)

        #expect(app.model.state == .signIn)
        #expect(app.model.reviewCard == nil)
        #expect(app.model.pendingReviewCard == nil)

        try await app.model.signIn()

        #expect(app.model.state == .main)
        #expect(app.model.reviewCard == nil)
        await ReviewCardWait.settle()
        #expect(app.model.reviewCard == nil)
        #expect(app.detailAPI.detailIDs == ["hl_1"])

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

        await ReviewCardWait.settle()

        #expect(control.model.state == .main)
        #expect(control.model.reviewCard?.highlightId == "hl_1")
        #expect(control.model.reviewCard?.phase == .loaded)
    }

    @Test("RVW-03 V49 앱이 앞에 있을 때 온 푸시(willPresent) → 보이는 방식 배너·목록·소리, reviewCard nil")
    func foregroundPushShowsBannerWithoutOpening() async throws {
        #expect(AppDelegate.foregroundPresentation == [.banner, .list, .sound])

        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)

        // 앞에 있을 때 온 푸시는 보이는 방식만 정하고 카드를 열지 않는다.
        await ReviewCardWait.settle()

        #expect(app.model.reviewCard == nil)
        #expect(app.model.pendingReviewCard == nil)
        #expect(app.detailAPI.detailIDs.isEmpty)
    }
}
