import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 로그아웃 막힘 문구를 설정과 동의 화면이 같은 키 하나로 쓰는지 본다(SEO-234).
@Suite
@MainActor
struct LogoutBlockedCopyTests {
    private static let features = "Chaekmeokja/Features/"

    @Test(
        "SEO-234 V4 카탈로그에 settings.logoutBlockedTitle·Message 키 0개, 앱 소스에 settingsLogoutBlocked 0번, SettingsView 제목 .agreementUploadingTitle, SettingsModel .agreementLogoutBlockedMessage( / 큐 2장 → \"사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요\". 대조군: 동의 화면도 같은 두 키"
    )
    func settingsUseAgreementKeys() async throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["settings.logoutBlockedTitle"] == nil)
        #expect(catalog.koValues["settings.logoutBlockedMessage"] == nil)
        #expect(catalog.koValues["agreement.uploadingTitle"] == ["올리는 중인 사진이 있어요"])
        #expect(
            catalog.koValues["agreement.logoutBlockedMessage"] == [
                "사진 %lld장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요"
            ])

        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja")
        #expect(files.count >= 50, "앱 소스를 읽지 못했다: \(files.count)개")
        var oldSymbol: [String] = []
        for path in files {
            if try MovedCopy.code(path).contains("settingsLogoutBlocked") { oldSymbol.append(path) }
        }
        #expect(oldSymbol.isEmpty, "\(oldSymbol)")

        let settingsView = try MovedCopy.code(Self.features + "Settings/SettingsView.swift")
        let settingsModel = try MovedCopy.code(Self.features + "Settings/SettingsModel.swift")
        #expect(MovedCopy.count(of: "String(localized: .agreementUploadingTitle)", in: settingsView) == 1)
        #expect(MovedCopy.count(of: ".agreementLogoutBlockedMessage(", in: settingsModel) == 1)

        // 대조군: 동의 화면은 원래 이 두 키를 쓴다.
        let agreementView = try MovedCopy.code(Self.features + "Agreement/AgreementView.swift")
        let agreementModel = try MovedCopy.code(Self.features + "Agreement/AgreementModel.swift")
        #expect(MovedCopy.count(of: "String(localized: .agreementUploadingTitle)", in: agreementView) == 1)
        #expect(MovedCopy.count(of: ".agreementLogoutBlockedMessage(", in: agreementModel) == 1)

        // 설정 화면의 막힘 문구
        let photoRoot = UploadQueueDirectory()
        let seeder = PhotoSeeder(root: photoRoot.url, userId: LibraryFixtures.userA, start: Date())
        let first = try await seeder.captured(at: Date())
        let second = try await seeder.captured(at: Date())
        let photoAPI = FakePhotoUploadAPI()
        photoAPI.failRegister(key: first.key, with: UploadQueueFixtures.offline)
        photoAPI.failRegister(key: second.key, with: UploadQueueFixtures.offline)
        let harness = SettingsLogoutHarness(photoRoot: photoRoot, photoAPI: photoAPI)
        defer { harness.tearDown() }
        await harness.model.start()
        try #require(harness.model.state == .main)
        let queue = try #require(harness.model.uploadQueue)
        try #require(await queue.pendingCount() == 2)
        let settings = harness.model.makeSettingsModel()

        settings.requestLogout()
        await settings.confirmLogout()
        await harness.settle()

        #expect(settings.logoutBlockedCount == 2)
        #expect(settings.logoutBlockedMessage == "사진 2장을 올리고 있어요. 모두 올라간 뒤에 로그아웃할 수 있어요")
    }
}
