import Foundation
import Testing

@testable import Chaekmeokja

/// 복습 카드나 세션 화면이 서재를 덮고 있으면 가이드가 저절로 뜨지 않는 연결(IOS-31).
/// 덮개 값은 `MainTabView.libraryIsCovered`로, 덮개가 걷힐 때 다시 부르는 것은 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct GuideCoverTests {
    @Test(
        """
        IOS-31 V13 reviewCard가 있는 AppModel에서 만든 서재 모델의 isCovered() true / presentedSession만 있어도 true \
        / 둘 다 nil이면 false. LibraryView.swift에 presentGuideIfFirstTime() 부름 1번 이상
        """
    )
    func reviewCardOrSessionCoversLibrary() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        await app.model.start()
        try #require(app.model.state == .main)
        let appModel = app.model

        // 둘 다 nil
        try #require(appModel.reviewCard == nil)
        try #require(appModel.presentedSession == nil)
        #expect(MainTabView.libraryIsCovered(appModel) == false)

        // 복습 카드가 떠 있음
        appModel.openReviewCard(highlightId: "hl_1", reviewId: "rv_1")
        await ReviewCardWait.cardLoaded(appModel)
        try #require(appModel.reviewCard != nil)
        #expect(MainTabView.libraryIsCovered(appModel) == true)

        // 같은 덮개를 받은 서재 모델은 가이드를 띄우지 않고 표시도 켜지 않는다.
        let guideStorage = TestDefaults()
        defer { guideStorage.tearDown() }
        let cacheDirectory = TestDirectory()
        defer { cacheDirectory.tearDown() }
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty())),
            cache: LibraryCache(directory: cacheDirectory.url),
            userID: LibraryFixtures.userA,
            isCovered: { MainTabView.libraryIsCovered(appModel) },
            guideStore: GuideStore(defaults: guideStorage.defaults),
            store: appModel.dataStore
        )
        library.presentGuideIfFirstTime()
        #expect(library.isGuidePresented == false)
        #expect(GuideStore(defaults: guideStorage.defaults).hasSeenGuide == false)

        // 복습 카드를 닫음 → 덮개 없음
        appModel.closeReviewCard()
        try #require(appModel.reviewCard == nil)
        #expect(MainTabView.libraryIsCovered(appModel) == false)

        // 세션 화면만 떠 있음
        appModel.presentSession(.reading(sessionId: "se_a"))
        try #require(appModel.presentedSession == .reading(sessionId: "se_a"))
        try #require(appModel.reviewCard == nil)
        #expect(MainTabView.libraryIsCovered(appModel) == true)
        library.presentGuideIfFirstTime()
        #expect(library.isGuidePresented == false)

        // 세션 화면을 닫음 → 둘 다 nil, 걷히면 뜬다.
        appModel.dismissSession()
        try #require(appModel.presentedSession == nil)
        #expect(MainTabView.libraryIsCovered(appModel) == false)
        library.presentGuideIfFirstTime()
        #expect(library.isGuidePresented == true)
        #expect(library.guideOpensFirstTime == true)

        // 화면 연결: 서재 탭이 덮개 값을 넘기고, 서재 화면이 덮개가 걷히면 다시 부른다.
        let mainTab = try Self.sourceWithoutComments(at: Self.mainTabView)
        let libraryView = try Self.sourceWithoutComments(at: Self.libraryView)

        #expect(Self.count(of: "isCovered:", in: mainTab) >= 1)
        #expect(Self.count(of: "libraryIsCovered(", in: mainTab) >= 2)
        #expect(Self.count(of: "presentGuideIfFirstTime()", in: libraryView) >= 1)
    }

    // MARK: - 소스 읽기

    private static let mainTabView = "Chaekmeokja/Features/MainTabs/MainTabView.swift"
    private static let libraryView = "Chaekmeokja/Features/Library/LibraryView.swift"

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        let text = try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
        return text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
