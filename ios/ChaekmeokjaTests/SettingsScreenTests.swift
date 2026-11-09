import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct SettingsScreenTests {
    @Test("SET-03 V1 서재의 설정 버튼 → 서재 경로 끝이 설정, GET /me 1번")
    func settingsButtonOpensSettings() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let library = LibraryHarness(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            directory: directory.url
        )
        await library.model.onAppear()
        let before = library.model.path

        library.model.openSettings()

        #expect(library.model.path.last == AppRoute.settings)
        #expect(library.model.path.count == before.count + 1)

        // 경로 끝의 설정 화면이 보이면 GET /me
        let meAPI = FakeMeAPI(.success(SettingsScreenFixtures.me()))
        let settings = SettingsModel(meAPI: meAPI, urlOpener: FakeURLOpener())
        await settings.load()

        #expect(meAPI.callCount == 1)
        #expect(settings.phase == .loaded)
    }

    @Test(
        "SET-03 V2 GET /me providers [\"apple\"], emailMasked \"ab***@icloud.com\" → \"Apple로 로그인\"과 그 이메일 / emailMasked null → 이메일 줄 없음"
    )
    func accountRowShowsProviderAndMaskedEmail() async throws {
        let withEmail = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(providers: ["apple"], emailMasked: "ab***@icloud.com")
        )

        #expect(withEmail.model.phase == .loaded)
        #expect(withEmail.model.providerText == "Apple로 로그인")
        #expect(withEmail.model.emailMasked == "ab***@icloud.com")

        // 이메일 없음
        let withoutEmail = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(providers: ["apple"], emailMasked: nil)
        )

        #expect(withoutEmail.model.phase == .loaded)
        #expect(withoutEmail.model.providerText == "Apple로 로그인")
        #expect(withoutEmail.model.emailMasked == nil)
    }

    @Test("SET-03 V2b providers [\"google\"] → \"google로 로그인\"")
    func otherProviderShowsRawValue() async throws {
        let harness = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(providers: ["google"], emailMasked: nil)
        )

        #expect(harness.model.phase == .loaded)
        #expect(harness.model.providerText == "google로 로그인")
    }

    @Test(
        "SET-01 V3 reviewEnabled true, reviewTime \"21:00\", hidePreview false → 토글 켬, \"오후 9:00\", 숨기기 꺼짐 / reviewTime \"00:30\" → \"오전 12:30\" / reviewEnabled false → 알림 시간 줄 누르기 없음"
    )
    func reviewSettingsShowServerValues() async throws {
        let evening = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, reviewTime: "21:00", hidePreview: false)
        )

        #expect(evening.model.phase == .loaded)
        #expect(evening.model.reviewEnabled == true)
        #expect(evening.model.reviewTimeText == "오후 9:00")
        #expect(evening.model.hidePreview == false)
        #expect(evening.model.isTimeRowEnabled == true)

        // 자정 30분
        let midnight = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: true, reviewTime: "00:30", hidePreview: false)
        )

        #expect(midnight.model.reviewTimeText == "오전 12:30")

        // 알림 꺼짐
        let off = await SettingsScreenHarness.loaded(
            SettingsScreenFixtures.me(reviewEnabled: false, reviewTime: "21:00", hidePreview: false)
        )

        #expect(off.model.reviewEnabled == false)
        #expect(off.model.isTimeRowEnabled == false)
    }

    @Test(
        "SET-06 V4 이용약관·개인정보 처리방침·문의하기 → 연 주소가 Info.plist TermsURL·PrivacyURL·SupportURL. 버전 줄이 CFBundleShortVersionString"
    )
    func helpRowsOpenInfoPlistLinksAndShowVersion() async throws {
        let harness = await SettingsScreenHarness.loaded(SettingsScreenFixtures.me())

        let termsValue = try #require(Bundle.main.object(forInfoDictionaryKey: "TermsURL") as? String)
        let privacyValue = try #require(Bundle.main.object(forInfoDictionaryKey: "PrivacyURL") as? String)
        let supportValue = try #require(Bundle.main.object(forInfoDictionaryKey: "SupportURL") as? String)
        let terms = try #require(URL(string: termsValue))
        let privacy = try #require(URL(string: privacyValue))
        let support = try #require(URL(string: supportValue))

        harness.model.openTerms()
        #expect(harness.urlOpener.openedURLs == [terms])

        harness.model.openPrivacy()
        #expect(harness.urlOpener.openedURLs == [terms, privacy])

        harness.model.openSupport()
        #expect(harness.urlOpener.openedURLs == [terms, privacy, support])

        let version = try #require(
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
        )
        #expect(harness.model.versionText == "버전 \(version)")
    }

    @Test("SET-03 V5 GET /me 연결 실패 → \"설정을 불러오지 못했어요\", 다시 해 보기에 200 → 설정")
    func loadFailureThenRetryShowsSettings() async throws {
        let meAPI = FakeMeAPI(
            .failure(SettingsScreenFixtures.offline),
            .success(SettingsScreenFixtures.me(providers: ["apple"], emailMasked: "ab***@icloud.com"))
        )
        let harness = SettingsScreenHarness(meAPI: meAPI)

        await harness.model.load()

        #expect(harness.model.phase == .failed)
        #expect(meAPI.callCount == 1)

        await harness.model.retry()

        #expect(meAPI.callCount == 2)
        #expect(harness.model.phase == .loaded)
        #expect(harness.model.providerText == "Apple로 로그인")
        #expect(harness.model.emailMasked == "ab***@icloud.com")
        #expect(harness.model.reviewTimeText == "오후 9:00")
    }
}
