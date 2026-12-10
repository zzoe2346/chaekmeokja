import Foundation
import Testing

@testable import Chaekmeokja

/// 설정 › 도움말의 줄 끝 아이콘. 앱 안 시트로 여는 줄은 바깥 화살표 대신 꺾쇠.
/// 아이콘 모양은 소스로, 누르면 어디로 열리는지는 모델과 opener로 본다.
@Suite
@MainActor
struct SettingsHelpChevronTests {
    @Test(
        "V1 설정 › 도움말 → SettingsView(주석 뺌)에 \"arrow.up.right\" 0번 / 대조군: 이용약관·개인정보 처리방침 → 앱 안 시트에 /terms·/privacy 차례로, 시스템 opener 0번"
    )
    func helpRowsEndWithChevronAndOpenInApp() throws {
        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsView.swift")
        #expect(MovedCopy.count(of: "arrow.up.right", in: view) == 0)

        // 대조군: 누르면 지금처럼 앱 안 시트로 연다.
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = InAppLegalHarness(defaults: storage.defaults)
        let settings = harness.model.makeSettingsModel()

        settings.openTerms()
        settings.openPrivacy()
        #expect(
            harness.pages.urls == [
                URL(string: "https://chaekmeokja.jeongseonghun.com/terms"),
                URL(string: "https://chaekmeokja.jeongseonghun.com/privacy"),
            ]
        )
        #expect(harness.system.openedURLs.isEmpty)
    }
}
