import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 개발 도구 시트의 동작(SEO-250). 값은 `DevToolsModel`, 가짜 서버, 따로 만든 `UserDefaults`로 본다.
@Suite
@MainActor
struct DevToolsModelTests {
    // MARK: - V3 계정 바꾸기

    @Test(
        """
        SEO-250 V3 저장한 이름 없음 → currentAccount "tester". QA 계정으로 바꾸기 → 로그아웃 뒤 개발 로그인 "tester" \
        순서로 한 번씩, .main, 저장 이름 "tester". 대조군: 저장 이름 "reader-b" → currentAccount "reader-b"
        """
    )
    func switchToQAAccount() async throws {
        let harness = DevToolsHarness()
        defer { harness.tearDown() }
        await harness.appModel.start()
        try #require(harness.appModel.state == .main)
        #expect(DevToolsModel.qaAccount == "tester")
        #expect(harness.tools.currentAccount == "tester")

        await harness.tools.switchAccount(to: DevToolsModel.qaAccount)

        #expect(harness.authAPI.events == ["logout", "dev:tester"])
        #expect(harness.appModel.state == .main)
        #expect(harness.tokenStore.load() == DevToolsFakeAuthAPI.devTokens)
        #expect(harness.defaults.string(forKey: "devLoginName") == "tester")
        #expect(harness.tools.currentAccount == "tester")
        #expect(harness.tools.isWorking == false)

        // 대조군: 이미 저장한 이름
        let saved = DevToolsHarness()
        defer { saved.tearDown() }
        saved.defaults.set("reader-b", forKey: "devLoginName")
        #expect(saved.tools.currentAccount == "reader-b")
    }

    @Test(
        """
        SEO-250 V3 다른 이름 "  QA2 " → 저장 이름 "qa2", 로그아웃 뒤 개발 로그인 "qa2", .main, currentAccount "qa2". \
        대조군: 빈 이름 "   " → 호출 0번, 저장 이름 없음, 토큰 그대로, .main
        """
    )
    func switchToOtherName() async throws {
        let blank = DevToolsHarness()
        defer { blank.tearDown() }
        await blank.appModel.start()
        try #require(blank.appModel.state == .main)

        await blank.tools.switchAccount(to: "   ")

        #expect(blank.authAPI.events.isEmpty)
        #expect(blank.defaults.string(forKey: "devLoginName") == nil)
        #expect(blank.tokenStore.load() == LaunchFixtures.tokens)
        #expect(blank.appModel.state == .main)

        let harness = DevToolsHarness()
        defer { harness.tearDown() }
        await harness.appModel.start()
        try #require(harness.appModel.state == .main)

        await harness.tools.switchAccount(to: "  QA2 ")

        #expect(harness.defaults.string(forKey: "devLoginName") == "qa2")
        #expect(harness.authAPI.events == ["logout", "dev:qa2"])
        #expect(harness.appModel.state == .main)
        #expect(harness.tokenStore.load() == DevToolsFakeAuthAPI.devTokens)
        #expect(harness.tools.currentAccount == "qa2")
    }

    @Test(
        """
        SEO-250 V3 개발 로그인 404(서버에서 꺼짐) → 던지지 않고 notice 한 줄, .signIn, isWorking false. \
        대조군: 성공 → .main
        """
    )
    func switchAccountFailureShowsNotice() async throws {
        let harness = DevToolsHarness(devLoginError: DevToolsFixtures.devLoginOff)
        defer { harness.tearDown() }
        await harness.appModel.start()
        try #require(harness.appModel.state == .main)

        await harness.tools.switchAccount(to: "qa2")

        #expect(harness.authAPI.events == ["logout", "dev:qa2"])
        #expect(harness.appModel.state == .signIn)
        let notice = try #require(harness.tools.notice)
        #expect(!notice.isEmpty)
        #expect(!notice.contains("\n"))
        #expect(harness.tools.isWorking == false)

        // 대조군: 같은 이름, 성공
        let ok = DevToolsHarness()
        defer { ok.tearDown() }
        await ok.appModel.start()
        try #require(ok.appModel.state == .main)
        await ok.tools.switchAccount(to: "qa2")
        #expect(ok.appModel.state == .main)
    }

    // MARK: - V4 사용 안내 되돌리기

    @Test(
        """
        SEO-250 V4 가이드를 본 기기 → 서재 onAppear isGuidePresented false. resetGuide() → hasSeenGuide false, \
        notice 한 줄, 저장 이름 "qa2" 그대로, 새 서재 onAppear → isGuidePresented true
        """
    )
    func resetGuideShowsGuideOnNextLibrary() async throws {
        let harness = DevToolsHarness()
        defer { harness.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        GuideStore(defaults: harness.defaults).markSeen()
        harness.defaults.set("qa2", forKey: "devLoginName")

        // 대조군: 되돌리기 전
        let before = Self.library(defaults: harness.defaults, directory: directory.url)
        await before.onAppear()
        #expect(before.isGuidePresented == false)

        harness.tools.resetGuide()

        #expect(GuideStore(defaults: harness.defaults).hasSeenGuide == false)
        let notice = try #require(harness.tools.notice)
        #expect(!notice.isEmpty)
        #expect(harness.defaults.string(forKey: "devLoginName") == "qa2")

        let after = Self.library(defaults: harness.defaults, directory: directory.url)
        await after.onAppear()
        #expect(after.isGuidePresented == true)
    }

    // MARK: - V5 화면 카탈로그

    @Test("SEO-250 V5 openCatalog() → 넘겨받은 카탈로그 열기 1번, 로그아웃 0번, .main 그대로. 부르기 전 → 0번")
    func openCatalogCallsClosure() async throws {
        let harness = DevToolsHarness()
        defer { harness.tearDown() }
        await harness.appModel.start()
        try #require(harness.appModel.state == .main)
        #expect(harness.catalog.count == 0)

        harness.tools.openCatalog()

        #expect(harness.catalog.count == 1)
        #expect(harness.authAPI.events.isEmpty)
        #expect(harness.appModel.state == .main)
    }

    // MARK: - V6 감상 채우기

    @Test(
        """
        SEO-250 V6 문장 20개 → fillFeelings()는 GET /highlights(bookId nil, query nil, cursor nil, limit 15) 한 번, \
        최근 15개(hl_01~hl_15)에 PUT 한 번씩: rating 1~5, 감정 1개 이상, memo 비지 않음. notice에 "15", hl_16은 감상 없음
        """
    )
    func fillFeelingsSavesRecentFifteen() async throws {
        let harness = DevToolsHarness(highlightCount: 20)
        defer { harness.tearDown() }
        #expect(DevToolsModel.fillCount == 15)

        await harness.tools.fillFeelings()

        #expect(
            harness.server.listCalls == [DevToolsListCall(bookId: nil, query: nil, cursor: nil, limit: 15)])
        let calls = harness.server.feelingCalls
        let expectedIds = (1...15).map { String(format: "hl_%02d", $0) }
        #expect(calls.map(\.id) == expectedIds)
        for call in calls {
            let rating = try #require(call.rating)
            #expect((1...5).contains(rating), "\(call.id) rating \(rating)")
            #expect(!call.emotions.isEmpty, "\(call.id) 감정 없음")
            #expect(!call.memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "\(call.id) memo 비어 있음")
        }
        #expect(harness.server.serverFeeling(id: "hl_15") != nil)
        #expect(harness.server.serverFeeling(id: "hl_16") == nil)
        let notice = try #require(harness.tools.notice)
        #expect(notice.contains("15"))
        #expect(!notice.contains("\n"))
        #expect(harness.tools.isWorking == false)
    }

    @Test(
        """
        SEO-250 V6 문장 4개 → PUT 4번, notice에 "4"이고 "15" 없음. 문장 0개 → PUT 0번, notice 한 줄
        """
    )
    func fillFeelingsWithFewerSentences() async throws {
        let few = DevToolsHarness(highlightCount: 4)
        defer { few.tearDown() }

        await few.tools.fillFeelings()

        #expect(few.server.feelingCalls.map(\.id) == ["hl_01", "hl_02", "hl_03", "hl_04"])
        let fewNotice = try #require(few.tools.notice)
        #expect(fewNotice.contains("4"))
        #expect(!fewNotice.contains("15"))

        let none = DevToolsHarness(highlightCount: 0)
        defer { none.tearDown() }

        await none.tools.fillFeelings()

        #expect(none.server.feelingCalls.isEmpty)
        let noneNotice = try #require(none.tools.notice)
        #expect(!noneNotice.isEmpty)
        #expect(none.tools.isWorking == false)
    }

    @Test(
        """
        SEO-250 V6 감상 채우기 중 → isWorking true, 끝나면 false. 문장 목록 연결 실패 → PUT 0번, notice 한 줄, \
        isWorking false. 3번째 PUT 500 → notice에 "15" 없음, isWorking false
        """,
        .timeLimit(.minutes(1))
    )
    func fillFeelingsWorkingAndFailure() async throws {
        let gate = UploadGate()
        let held = DevToolsHarness(highlightCount: 20, gate: gate)
        defer { held.tearDown() }
        let tools = held.tools
        let task = Task { await tools.fillFeelings() }
        await gate.arrival()
        #expect(tools.isWorking == true)
        gate.open()
        await task.value
        #expect(tools.isWorking == false)

        let offline = DevToolsHarness(highlightCount: 20)
        defer { offline.tearDown() }
        offline.server.failList(call: 1, DevToolsFixtures.offline)

        await offline.tools.fillFeelings()

        #expect(offline.server.feelingCalls.isEmpty)
        let offlineNotice = try #require(offline.tools.notice)
        #expect(!offlineNotice.isEmpty)
        #expect(!offlineNotice.contains("\n"))
        #expect(offline.tools.isWorking == false)

        let broken = DevToolsHarness(highlightCount: 20)
        defer { broken.tearDown() }
        broken.server.failFeeling(call: 3, DevToolsFixtures.serverError)

        await broken.tools.fillFeelings()

        let brokenNotice = try #require(broken.tools.notice)
        #expect(!brokenNotice.contains("15"))
        #expect(broken.tools.isWorking == false)
    }

    // MARK: - V6 감상 지우기

    @Test(
        """
        SEO-250 V6 감상 있는 문장 25개(한 쪽 최대 20개) → clearFeelings()는 첫 쪽 cursor nil부터 nextCursor 끝까지 받아 \
        25개 모두 PUT(rating nil, emotions [], memo "") 한 번씩, 서버 감상 0개, notice에 "25"
        """
    )
    func clearFeelingsClearsAll() async throws {
        let harness = DevToolsHarness(highlightCount: 25)
        defer { harness.tearDown() }
        harness.server.seedFeelingsOnAll()

        await harness.tools.clearFeelings()

        let lists = harness.server.listCalls
        #expect(lists.first?.cursor == nil)
        #expect(lists.allSatisfy { $0.bookId == nil && $0.query == nil })
        let calls = harness.server.feelingCalls
        #expect(calls.count == 25)
        #expect(Set(calls.map(\.id)) == Set(harness.server.allIds))
        #expect(calls.allSatisfy { $0.rating == nil && $0.emotions.isEmpty && $0.memo == "" })
        #expect(harness.server.allIds.allSatisfy { harness.server.serverFeeling(id: $0) == nil })
        let notice = try #require(harness.tools.notice)
        #expect(notice.contains("25"))
        #expect(!notice.contains("\n"))
        #expect(harness.tools.isWorking == false)
    }

    @Test(
        """
        SEO-250 V6 감상 지우기 중 2번째 쪽 GET 연결 실패 → 던지지 않고 notice 한 줄에 "25" 없음, isWorking false
        """
    )
    func clearFeelingsListFailure() async throws {
        let harness = DevToolsHarness(highlightCount: 25)
        defer { harness.tearDown() }
        harness.server.seedFeelingsOnAll()
        harness.server.failList(call: 2, DevToolsFixtures.offline)

        await harness.tools.clearFeelings()

        let notice = try #require(harness.tools.notice)
        #expect(!notice.isEmpty)
        #expect(!notice.contains("25"))
        #expect(harness.tools.isWorking == false)
    }

    // MARK: - 도우미

    private static func library(defaults: UserDefaults, directory: URL) -> LibraryModel {
        LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.empty())),
            cache: LibraryCache(directory: directory),
            userID: LibraryFixtures.userA,
            guideStore: GuideStore(defaults: defaults),
            store: DataStore()
        )
    }
}
