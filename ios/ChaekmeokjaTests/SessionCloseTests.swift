import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct SessionCloseTests {
    @Test("SES-03 V74 독서 끝 404 → 세션 화면 닫힘, 서재에 \"독서를 찾지 못했어요\". 대조군: 문구 없이 닫기 → 서재 문구 없음")
    func notFoundClosesWithLibraryNotice() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let appModel = SignedInLibraryHarness(defaults: defaults.defaults, directory: directory.url).model
        appModel.presentSession(.reading(sessionId: "se_1"))
        #expect(appModel.presentedSession == .reading(sessionId: "se_1"))
        #expect(appModel.libraryNotice == nil)

        appModel.closeSession(notice: "독서를 찾지 못했어요")

        #expect(appModel.presentedSession == nil)
        #expect(appModel.libraryNotice == "독서를 찾지 못했어요")

        // 서재가 보이면 지운다
        appModel.clearLibraryNotice()

        #expect(appModel.libraryNotice == nil)

        // 대조군: 문구 없이 닫기
        appModel.presentSession(.summary(sessionId: "se_2"))
        appModel.closeSession(notice: nil)

        #expect(appModel.presentedSession == nil)
        #expect(appModel.libraryNotice == nil)
    }

    @Test("SES-03 V79 .action·.summary 임시 화면의 \"서재로 돌아가기\" → 세션 화면 닫힘, GET /library 1번 더")
    func backToLibraryReloads() async throws {
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = AppSessionLibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(StartModeFixtures.library(openSession: nil))),
            defaults: defaults.defaults,
            directory: directory.url
        )
        await harness.library.onAppear()
        #expect(harness.libraryAPI.callCount == 1)

        // .summary
        harness.appModel.presentSession(.summary(sessionId: "se_1"))
        harness.appModel.closeSession(notice: nil)
        await harness.library.sessionDidClose()

        #expect(harness.appModel.presentedSession == nil)
        #expect(harness.appModel.libraryNotice == nil)
        #expect(harness.libraryAPI.callCount == 2)

        // .action
        harness.appModel.presentSession(.action(sessionId: "se_2"))
        harness.appModel.closeSession(notice: nil)
        await harness.library.sessionDidClose()

        #expect(harness.appModel.presentedSession == nil)
        #expect(harness.libraryAPI.callCount == 3)
    }
}
