import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// SEO-228이 바꾼 상태를 `-screen X -state Y`와 카탈로그로 여는 것(SEO-222 방식).
@MainActor
@Suite
struct ScreenStateCapsuleTests {
    /// 연 앱의 `DataStore`로 그린 책 bk_1 상세 모델.
    private static func bookDetail(_ launch: ScreenLaunch) async -> BookDetailModel {
        let model = BookDetailModel(id: "bk_1", store: launch.appModel.dataStore, openRoute: { _ in })
        await model.onAppear()
        return model
    }

    /// 연 앱의 서재 가짜로 그린 서재 모델. 가이드 기록은 따로 둔 저장소에.
    private static func library(_ launch: ScreenLaunch, suite: String) async -> LibraryModel {
        UserDefaults().removePersistentDomain(forName: suite)
        let model = LibraryModel(
            libraryAPI: launch.appModel.libraryAPI,
            cache: launch.appModel.libraryCache,
            userID: launch.appModel.userID ?? "",
            guideStore: GuideStore(defaults: UserDefaults(suiteName: suite) ?? .standard),
            store: launch.appModel.dataStore
        )
        await model.onAppear()
        return model
    }

    @Test(
        "SEO-228 -screen book -state finishedBook → 책 상세 칩 \"다 읽음\", 카탈로그에 book.finishedBook 줄. 대조군: standard → \"읽는 중\""
    )
    func finishedBook() async {
        let launch = ScreenLaunch(.book, state: .finishedBook)
        await launch.open()

        #expect(launch.state == .finishedBook)
        #expect(launch.content == .route(.book("bk_1")))
        let model = await Self.bookDetail(launch)
        #expect(model.statusChipText == "다 읽음")
        #expect(ScreenCatalog.entries.contains { $0.screen == .book && $0.state == .finishedBook })

        // 대조군
        let standard = ScreenLaunch(.book)
        await standard.open()
        let standardModel = await Self.bookDetail(standard)
        #expect(standardModel.statusChipText == "읽는 중")
    }

    @Test(
        "SEO-228 -screen library -state morePending → 이어서 하기 2줄과 더 보기, 펴면 3줄이고 하나는 \"마치기만 남음\"(warn), 다 읽은 책 있음, 카탈로그 줄. 대조군: standard → warn 칩 없음"
    )
    func morePending() async {
        let launch = ScreenLaunch(.library, state: .morePending)
        await launch.open()

        #expect(launch.state == .morePending)
        #expect(launch.content == .root)
        #expect(launch.appModel.selectedTab == .home)
        let model = await Self.library(launch, suite: "com.chaekmeokja.test.screenState.morePending")

        #expect(model.visiblePending.count == 2)
        #expect(model.morePendingText != nil)
        #expect((model.library?.finishedBookCount ?? 0) > 0)
        model.expandPending()
        #expect(model.visiblePending.count == 3)
        #expect(model.showsCollapsePending == true)
        let finishOnly = model.visiblePending.filter { model.chipTone(for: $0) == .warn }
        #expect(finishOnly.count == 1)
        #expect(finishOnly.map { model.chipText(for: $0) } == ["마치기만 남음"])
        #expect(ScreenCatalog.entries.contains { $0.screen == .library && $0.state == .morePending })

        // 대조군: 기본 서재에는 마치기만 남은 칩이 없다.
        let standard = ScreenLaunch(.library)
        await standard.open()
        let standardModel = await Self.library(standard, suite: "com.chaekmeokja.test.screenState.standard")
        standardModel.expandPending()
        #expect(!standardModel.visiblePending.contains { standardModel.chipTone(for: $0) == .warn })
    }
}
