import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 설정 › 도움말의 '개발자와 소통하기'(SEO-153). 메일 가능·불가 두 갈래는 `canSendMail`을 가짜로 넣어 본다.
@Suite
@MainActor
struct SettingsContactMailTests {
    @Test(
        "SEO-153 V1 설정 › 도움말 → 화면 글자에 \"문의하기\" 0번, \"개발자와 소통하기\" 줄 1번, 그 아래 \"기능 건의, 버그 제보 다 좋아요!\"가 DSColor.inkSecondary"
    )
    func helpSectionShowsContactRowWithCaption() throws {
        let symbols = try MovedCopy.symbolValues()
        #expect(symbols["settingsContact"] == ["개발자와 소통하기"])
        #expect(symbols["settingsContactCaption"] == ["기능 건의, 버그 제보 다 좋아요!"])

        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsView.swift")
        let help = try #require(
            MovedCopy.block(after: "Section(String(localized: .settingsHelp))", in: view),
            "도움말 섹션을 찾지 못했다")
        #expect(MovedCopy.shownCount(of: "문의하기", in: help, symbols: symbols) == 0)
        #expect(MovedCopy.count(of: ".settingsContact)", in: help) == 1)
        #expect(MovedCopy.count(of: ".settingsContactCaption)", in: help) == 1)
        #expect(MovedCopy.count(of: "DSColor.inkSecondary", in: help) >= 1)
        #expect(MovedCopy.count(of: "model.contactDeveloper()", in: help) == 1)

        // 대조군: 다른 도움말 줄은 그대로 있다.
        #expect(MovedCopy.count(of: ".settingsTerms)", in: help) == 1)
        #expect(MovedCopy.count(of: ".settingsPrivacy)", in: help) == 1)
    }

    @Test(
        "SEO-153 V2 메일 계정 있음(canSendMail true) → contactDeveloper()에 작성 창 뜸, 받는 사람 chaekmeokja@gmail.com, 제목 \"[책먹자] 개발자와 소통하기\", 알림 안 뜸, 바깥 opener 0번 / 보내기·취소(dismissMailCompose) → 작성 창 닫힘"
    )
    func mailAccountOpensComposeAndReturns() async throws {
        let screen = await ContactScreen.loaded(canSendMail: true)
        #expect(screen.model.isMailComposePresented == false)

        screen.model.contactDeveloper()

        #expect(screen.model.isMailComposePresented == true)
        #expect(screen.model.isNoMailAlertPresented == false)
        #expect(screen.model.contactMail.recipient == "chaekmeokja@gmail.com")
        #expect(screen.model.contactMail.subject == "[책먹자] 개발자와 소통하기")
        #expect(screen.urlOpener.openedURLs.isEmpty)

        // 보내기
        screen.model.dismissMailCompose()
        #expect(screen.model.isMailComposePresented == false)
        #expect(screen.model.isNoMailAlertPresented == false)
        #expect(screen.model.phase == .loaded)

        // 취소: 다시 열고 닫아도 설정으로 돌아온다.
        screen.model.contactDeveloper()
        #expect(screen.model.isMailComposePresented == true)
        screen.model.dismissMailCompose()
        #expect(screen.model.isMailComposePresented == false)
        #expect(screen.model.isNoMailAlertPresented == false)
    }

    @Test(
        "SEO-153 V3 본문 → 앱 버전(설정 바닥글 \"버전 X\"의 X)·기기 모델·iOS 버전이 들어감 / 대조군: emailMasked \"ab***@icloud.com\"·id \"usr_settings_1\"·토큰은 없음"
    )
    func bodyHasAppAndDeviceButNoAccount() async throws {
        let body = ContactMailDraft.body(
            appVersion: "1.2.3", deviceModel: "iPhone17,3", systemVersion: "26.1")
        #expect(body.contains("1.2.3"))
        #expect(body.contains("iPhone17,3"))
        #expect(body.contains("26.1"))

        // 실제 화면 모델의 본문: 바닥글과 같은 버전, 이 기기의 iOS 버전.
        let screen = await ContactScreen.loaded(canSendMail: true)
        let version = try #require(
            Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String)
        #expect(screen.model.versionText == "버전 \(version)")
        let live = screen.model.contactMail.body
        #expect(live.contains(version))
        #expect(live.contains(UIDevice.current.systemVersion))

        // 대조군: 계정 값은 들어가지 않는다.
        for secret in ["ab***@icloud.com", "ab***", "icloud", "usr_settings_1"] {
            #expect(!live.contains(secret), "\(secret)")
        }

        // 대조군: 로그인한 앱(AppModel)이 만든 설정 모델의 본문에도 토큰·계정 값이 없다.
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let app = InAppLegalHarness(defaults: storage.defaults)
        await app.model.start()
        let settings = app.model.makeSettingsModel()
        await settings.load()
        try #require(settings.phase == .loaded)
        let appBody = settings.contactMail.body
        let me = LaunchFixtures.me()
        var secrets = [LaunchFixtures.tokens.accessToken, LaunchFixtures.tokens.refreshToken, me.id]
        if let email = me.emailMasked { secrets.append(email) }
        for secret in secrets {
            #expect(!appBody.contains(secret), "\(secret)")
        }
        #expect(appBody.contains(version))
    }

    @Test(
        "SEO-153 V4 메일 계정 없음(canSendMail false) → 알림 \"메일을 보낼 수 없어요\"에 주소와 \"주소 복사\", 누르면 클립보드에 chaekmeokja@gmail.com, 작성 창 안 뜸 / 대조군: canSendMail true → 알림 안 뜸"
    )
    func noMailAccountShowsAddressToCopy() async throws {
        let symbols = try MovedCopy.symbolValues()
        #expect(symbols["settingsContactNoMailTitle"] == ["메일을 보낼 수 없어요"])
        #expect(symbols["settingsContactCopy"] == ["주소 복사"])
        #expect(
            String(localized: .settingsContactNoMailMessage("chaekmeokja@gmail.com")).contains("chaekmeokja@gmail.com"))

        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(MovedCopy.count(of: ".settingsContactNoMailTitle", in: view) >= 1)
        #expect(MovedCopy.count(of: ".settingsContactCopy)", in: view) >= 1)
        #expect(MovedCopy.count(of: "model.copyContactAddress()", in: view) >= 1)
        #expect(MovedCopy.count(of: "isNoMailAlertPresented", in: view) >= 1)
        #expect(MovedCopy.count(of: "isMailComposePresented", in: view) >= 1)

        let pasteboard = try #require(
            UIPasteboard(name: UIPasteboard.Name("SettingsContactMailTests"), create: true))
        defer { UIPasteboard.remove(withName: pasteboard.name) }
        pasteboard.string = "fake-before"

        let screen = await ContactScreen.loaded(canSendMail: false, pasteboard: pasteboard)
        screen.model.contactDeveloper()

        #expect(screen.model.isNoMailAlertPresented == true)
        #expect(screen.model.isMailComposePresented == false)
        #expect(pasteboard.string == "fake-before")

        screen.model.copyContactAddress()
        #expect(pasteboard.string == "chaekmeokja@gmail.com")

        screen.model.dismissNoMailAlert()
        #expect(screen.model.isNoMailAlertPresented == false)
        #expect(screen.model.isMailComposePresented == false)

        // 대조군: 메일 계정이 있으면 알림이 뜨지 않고 클립보드도 그대로다.
        pasteboard.string = "fake-before"
        let withMail = await ContactScreen.loaded(canSendMail: true, pasteboard: pasteboard)
        withMail.model.contactDeveloper()
        #expect(withMail.model.isNoMailAlertPresented == false)
        #expect(withMail.model.isMailComposePresented == true)
        #expect(pasteboard.string == "fake-before")
    }

    @Test(
        "SEO-153 V5 Info.plist SupportEmail → chaekmeokja@gmail.com이고 site/support.html의 이메일과 같다 / 대조군: SupportURL 키는 남음"
    )
    func supportEmailMatchesSite() throws {
        let email = try #require(Bundle.main.object(forInfoDictionaryKey: "SupportEmail") as? String)
        #expect(email == "chaekmeokja@gmail.com")

        let site = MovedCopy.iosRoot.deletingLastPathComponent().appendingPathComponent("site/support.html")
        let html = try String(contentsOf: site, encoding: .utf8)
        #expect(html.contains("chaekmeokja@gmail.com"))

        // 대조군: 웹 지원 페이지 주소 키는 지우지 않는다.
        let supportURL = try #require(Bundle.main.object(forInfoDictionaryKey: "SupportURL") as? String)
        #expect(supportURL == "https://chaekmeokja.jeongseonghun.com/support")
    }
}

/// `SettingsModel` 하나와 그 가짜. 메일 가능 여부와 클립보드를 넣는다.
@MainActor
private struct ContactScreen {
    let model: SettingsModel
    let urlOpener: FakeURLOpener

    static func loaded(canSendMail: Bool, pasteboard: UIPasteboard = .general) async -> ContactScreen {
        let urlOpener = FakeURLOpener()
        let model = SettingsModel(
            meAPI: FakeMeAPI(.success(SettingsScreenFixtures.me())),
            urlOpener: urlOpener,
            canSendMail: { canSendMail },
            pasteboard: pasteboard
        )
        await model.load()
        return ContactScreen(model: model, urlOpener: urlOpener)
    }
}
