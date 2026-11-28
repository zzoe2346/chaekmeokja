import Foundation
import Testing

@testable import Chaekmeokja

/// 설정 › 도움말의 줄 끝 아이콘(SEO-179). 앱 안 시트로 여는 줄은 바깥 화살표 대신 꺾쇠.
/// 아이콘 모양은 소스로, 누르면 어디로 열리는지는 모델과 opener로 본다.
@Suite
@MainActor
struct SettingsHelpChevronTests {
    @Test(
        "SEO-179 V1 설정 › 도움말 → SettingsView(주석 뺌)에 \"arrow.up.right\" 0번, \"chevron.right\" 1번 이상, 도움말 섹션에 이용약관·개인정보 처리방침·문의하기·오픈소스 라이선스 줄 1번씩 / 대조군: 이용약관·개인정보 처리방침·문의하기 → 앱 안 시트에 /terms·/privacy·/support 차례로, 시스템 opener 0번"
    )
    func helpRowsEndWithChevronAndOpenInApp() throws {
        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(MovedCopy.count(of: "arrow.up.right", in: view) == 0)
        #expect(MovedCopy.count(of: "\"chevron.right\"", in: view) >= 1)

        let help = try #require(
            MovedCopy.block(after: "Section(String(localized: .settingsHelp))", in: view),
            "도움말 섹션을 찾지 못했다")
        for symbol in [".settingsTerms)", ".settingsPrivacy)", ".settingsSupport)", ".settingsOpenSourceLicenses)"] {
            #expect(MovedCopy.count(of: symbol, in: help) == 1, "\(symbol)")
        }

        // 대조군: 누르면 지금처럼 앱 안 시트로 연다.
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = InAppLegalHarness(defaults: storage.defaults)
        let settings = harness.model.makeSettingsModel()

        settings.openTerms()
        settings.openPrivacy()
        settings.openSupport()
        #expect(
            harness.pages.urls == [
                URL(string: "https://chaekmeokja.jeongseonghun.com/terms"),
                URL(string: "https://chaekmeokja.jeongseonghun.com/privacy"),
                URL(string: "https://chaekmeokja.jeongseonghun.com/support"),
            ]
        )
        #expect(harness.system.openedURLs.isEmpty)
    }
}
