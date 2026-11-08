import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct ScreenStateSecretTests {
    /// 글자 하나에 비밀 값이 들어 있으면 그 값을 돌려준다.
    private static func leaked(_ secrets: [String], in texts: [String]) -> [String] {
        secrets.filter { secret in texts.contains { $0.contains(secret) } }
    }

    /// `String(describing:)`와 `String(reflecting:)` 둘 다.
    private static func descriptions(_ value: Any?) -> [String] {
        [String(describing: value), String(reflecting: value)]
    }

    @Test(
        "RVW-01 V59 V20·V27·V51 시나리오 뒤 화면 모델 상태와 에러 값의 String(describing:) → V20의 서명 주소 문자열과 V51의 토큰 \"ab01\"을 포함하지 않는다"
    )
    func screenStateHasNoSignedURLOrPushToken() async throws {
        var texts: [String] = []

        // V20: 원본 사진을 열고 닫고 다시 엶
        let url = PhotoFixtures.signedURL()
        PhotoStubURLProtocol.register(url, .data(PhotoFixtures.imageBytes()))
        defer { PhotoStubURLProtocol.unregister(url) }
        let photosAPI = FakePhotosAPI(.success(PhotoFixtures.fresh(url)))
        let photo = PhotoDetailHarness(
            photosAPI: photosAPI,
            fetcher: EphemeralImageFetcher(configuration: PhotoStubURLProtocol.configuration())
        )
        await photo.model.onAppear()
        try #require(photo.model.hasPhoto)
        await photo.model.openPhoto()
        try #require(photosAPI.callCount == 1)
        texts += Self.descriptions(photo.model)
        texts += Self.descriptions(photo.model.phase)
        texts += Self.descriptions(photo.model.photoState)
        texts += Self.descriptions(photo.model.detail)
        texts += Self.descriptions(photo.model.statusMessage)
        texts += Self.descriptions(photo.loader)
        photo.model.closePhoto()
        await photo.model.openPhoto()
        texts += Self.descriptions(photo.model)
        texts += Self.descriptions(photo.model.photoState)

        // V27: 직접 고치기 저장
        let edit = EditHarness(
            detail: HighlightDetailFixtures.detail(id: "hl_1", text: "작은 습관이 큰 차이를 만든다", page: 132),
            editAPI: EditFakeHighlightAPI(.success(HighlightDetailFixtures.detail(id: "hl_1", text: "새 글", page: 132)))
        )
        await edit.model.onAppear()
        edit.model.startEdit()
        edit.model.editText = "  새 글  "
        await edit.model.saveEdit()
        try #require(edit.editAPI.editCount == 1)
        texts += Self.descriptions(edit.model)
        texts += Self.descriptions(edit.model.phase)
        texts += Self.descriptions(edit.model.detail)
        texts += Self.descriptions(edit.model.editError)
        texts += Self.descriptions(edit.recorder.changes)

        // V51: .main에서 토큰 0xAB 0x01 받음, 그리고 PUT이 실패한 같은 일
        let device = DeviceRegisterHarness()
        defer { device.tearDown() }
        await device.model.start()
        try #require(device.model.state == .main)
        await device.waitForEnteredMain()
        await device.model.didRegisterForRemoteNotifications(deviceToken: DeviceRegisterFixtures.token)
        await device.waitUntil { !device.devicesAPI.calls.isEmpty }
        await device.settle()
        try #require(device.devicesAPI.calls.map(\.pushToken) == ["ab01"])
        texts += Self.descriptions(device.model)
        texts += Self.descriptions(device.model.state)
        texts += Self.descriptions(device.model.pushRegistrar)

        let failing = DeviceRegisterHarness(
            devicesAPI: DeviceRegisterFakeDevicesAPI(.failure(DeviceRegisterFixtures.offline))
        )
        defer { failing.tearDown() }
        await failing.model.start()
        try #require(failing.model.state == .main)
        await failing.waitForEnteredMain()
        await failing.model.didRegisterForRemoteNotifications(deviceToken: DeviceRegisterFixtures.token)
        await failing.waitUntil { !failing.devicesAPI.calls.isEmpty }
        await failing.settle()
        try #require(failing.devicesAPI.calls.count == 1)
        texts += Self.descriptions(failing.model)
        texts += Self.descriptions(failing.model.state)
        texts += Self.descriptions(failing.model.pushRegistrar)
        texts += Self.descriptions(DeviceRegisterFixtures.offline)

        let signature = try #require(url.query)
        let secrets = [url.absoluteString, signature, "ab01"]

        #expect(Self.leaked(secrets, in: texts).isEmpty)
    }
}
