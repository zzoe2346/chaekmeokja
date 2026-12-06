import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 독서 중(S05) 위 표지가 책 표지 그림 주소를 받는다(책 검색으로 넣은 책, `coverUrl`).
/// 주소가 없는 책은 지금처럼 색 표지다.
@MainActor
@Suite
struct ReadingCoverPictureTests {
    @Test("독서 중 책에 표지 그림 주소가 있음 → 받은 뒤 bookCoverURL == 그 주소. 대조군: 주소 없는 책 → nil(색 표지)")
    func coverURLFollowsBook() async {
        let url = URL(string: "https://example.invalid/covers/bk_1.jpg")!
        var pictured = BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle)
        pictured.coverUrl = url
        let model = Self.model(book: pictured)

        #expect(model.bookCoverURL == nil)

        await model.onAppear()

        #expect(model.bookTitle == "아주 작은 습관의 힘")
        #expect(model.bookCoverURL == URL(string: "https://example.invalid/covers/bk_1.jpg"))

        // 대조군: 표지 그림이 없는 책은 제목만 받고 주소는 없다.
        let plain = Self.model(book: BookDetailFixtures.book(id: "bk_1", title: ReadingFixtures.bookTitle))
        await plain.onAppear()

        #expect(plain.bookTitle == "아주 작은 습관의 힘")
        #expect(plain.bookCoverURL == nil)
    }

    @Test("-screen reading -state coverPicture → 독서 중 표지 주소가 있고 그 그림이 미리 들어 있음. 대조군: standard → 주소 nil")
    func screenStateHasCoverPicture() async throws {
        let launch = ScreenLaunch(.reading, state: .coverPicture)
        await launch.open()
        let model = Self.model(launch)
        await model.onAppear()

        #expect(launch.appModel.presentedSession == .reading(sessionId: ScreenLaunch.sessionId))
        let url = try #require(model.bookCoverURL)
        #expect(CoverImageStore.cached(url) != nil)

        let standard = ScreenLaunch(.reading)
        await standard.open()
        let plain = Self.model(standard)
        await plain.onAppear()

        #expect(plain.bookTitle != nil)
        #expect(plain.bookCoverURL == nil)
    }

    // MARK: - 도우미

    private static func model(book: BookDetail) -> ReadingModel {
        ReadingModel(
            sessionId: ReadingFixtures.sessionId,
            sessionAPI: FakeSessionReadingAPI(),
            store: DataStore(bookDetailAPI: FakeBookDetailAPI(.success(book))),
            uploadQueue: nil,
            onRoute: { _ in },
            onNotFound: {}
        )
    }

    /// 세션 화면(`SessionFlowView`)이 만드는 것처럼 그 앱의 세션 API와 저장소로 만든다.
    private static func model(_ launch: ScreenLaunch) -> ReadingModel {
        ReadingModel(
            sessionId: ScreenLaunch.sessionId,
            sessionAPI: launch.appModel.sessionReadingAPI,
            store: launch.appModel.dataStore,
            uploadQueue: nil,
            onRoute: { _ in },
            onNotFound: {}
        )
    }
}
