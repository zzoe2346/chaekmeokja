import APIClient
import Foundation
import Observation
import Testing

@testable import Chaekmeokja

@MainActor
@Suite
struct OpenSessionTests {
    @Test("SES-01 V9 GET /library 200에 openSession.id \"se_o\" → .reading(\"se_o\") / openSession null → 세션 화면 없음")
    func freshLibraryWithOpenSessionPresentsReading() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let harness = StartModeLibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(StartModeFixtures.library(openSession: StartModeFixtures.openSession))),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.libraryAPI.callCount == 1)
        #expect(harness.presented.routes == [.reading(sessionId: "se_o")])

        // openSession null
        let emptyDirectory = TestDirectory()
        defer { emptyDirectory.tearDown() }
        let none = StartModeLibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(StartModeFixtures.library(openSession: nil))),
            directory: emptyDirectory.url
        )

        await none.model.onAppear()
        await BookPickerWaiting.settle()

        #expect(none.libraryAPI.callCount == 1)
        #expect(none.model.phase == .loaded)
        #expect(none.presented.routes.isEmpty)
    }

    @Test("SES-01 V10 연결 실패라 캐시를 보이는데 캐시에 openSession이 있음 → 세션 화면 없음")
    func cachedOpenSessionDoesNotPresent() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        LibraryCache(directory: directory.url)
            .save(StartModeFixtures.library(openSession: StartModeFixtures.openSession), userID: LibraryFixtures.userA)
        let harness = StartModeLibraryHarness(
            libraryAPI: FakeLibraryAPI(.failure(LibraryFixtures.offline)),
            directory: directory.url
        )

        await harness.model.onAppear()
        await BookPickerWaiting.settle()

        #expect(harness.model.isOffline)
        #expect(harness.model.library?.openSession?.id == "se_o")
        #expect(harness.presented.routes.isEmpty)
    }

    @Test("SES-01 V11 세션 화면이 이미 .review(\"se_r\")로 떠 있는데 GET /library에 openSession \"se_o\" → 그대로 .review(\"se_r\")")
    func presentedReviewStaysWhenLibraryHasOpenSession() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let harness = AppSessionLibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(StartModeFixtures.library(openSession: StartModeFixtures.openSession))),
            defaults: defaults.defaults,
            directory: directory.url
        )
        harness.appModel.presentSession(.review(sessionId: "se_r"))
        #expect(harness.appModel.presentedSession == .review(sessionId: "se_r"))

        await harness.library.onAppear()
        await harness.library.sceneBecameActive()
        await BookPickerWaiting.settle()

        #expect(harness.libraryAPI.callCount == 2)
        #expect(harness.appModel.presentedSession == .review(sessionId: "se_r"))
    }

    @Test(
        "SES-01 V78 세션 화면을 닫은 뒤 앞으로 옴으로 받은 GET /library의 openSession \"se_o\" → .reading(\"se_o\"). presentSession(.reading(\"se_a\")) 두 번 → 세션 화면 1개. 대조군: 닫은 뒤 다시 → 열림"
    )
    func openSessionAfterDismissAndSinglePresentation() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let defaults = TestDefaults()
        defer { defaults.tearDown() }
        let harness = AppSessionLibraryHarness(
            libraryAPI: FakeLibraryAPI(
                .success(StartModeFixtures.library(openSession: nil)),
                .success(StartModeFixtures.library(openSession: StartModeFixtures.openSession))
            ),
            defaults: defaults.defaults,
            directory: directory.url
        )
        let app = harness.appModel

        await harness.library.onAppear()
        #expect(app.presentedSession == nil)

        // 두 번 → 1개
        let presentations = ChangeCounter()
        withObservationTracking {
            _ = app.presentedSession
        } onChange: {
            presentations.increment()
        }
        app.presentSession(.reading(sessionId: "se_a"))
        withObservationTracking {
            _ = app.presentedSession
        } onChange: {
            presentations.increment()
        }
        app.presentSession(.reading(sessionId: "se_a"))
        #expect(presentations.value == 1)
        #expect(app.presentedSession == .reading(sessionId: "se_a"))

        // 대조군: 닫은 뒤 다시 → 열림
        app.dismissSession()
        #expect(app.presentedSession == nil)
        app.presentSession(.reading(sessionId: "se_a"))
        #expect(app.presentedSession == .reading(sessionId: "se_a"))

        // 닫은 뒤 앞으로 옴 → openSession "se_o"
        app.dismissSession()
        #expect(app.presentedSession == nil)
        await harness.library.sceneBecameActive()
        await BookPickerWaiting.until { app.presentedSession != nil }

        #expect(harness.libraryAPI.callCount == 2)
        #expect(app.presentedSession == .reading(sessionId: "se_o"))
    }
}
