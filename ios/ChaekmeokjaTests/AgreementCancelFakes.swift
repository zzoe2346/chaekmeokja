import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 동의 화면 "취소"(AUTH-04, `2026-11-16-ios-qa13-start`) 테스트가 쓰는 가짜와 도우미.

/// `POST /auth/logout` 가짜. 부른 수를 세고, `gate`를 주면 센 뒤 문이 열릴 때까지 붙잡는다. 끝나면 토큰을 지운다.
final class CancelFakeAuthAPI: AuthAPI, Sendable {
    private let tokenStore: any TokenStore
    private let gate: UploadGate?
    private let count = Mutex(0)

    init(tokenStore: any TokenStore, gate: UploadGate? = nil) {
        self.tokenStore = tokenStore
        self.gate = gate
    }

    var logoutCallCount: Int {
        count.withLock { $0 }
    }

    func login(apple credential: AppleCredential) async throws {
        throw APIError.unexpected(status: 0)
    }

    func logout() async {
        count.withLock { $0 += 1 }
        if let gate {
            await gate.wait()
        }
        tokenStore.clear()
    }
}

/// `POST /me/agreements` 가짜. 부른 수를 세고, `gate`를 주면 센 뒤 문이 열릴 때까지 붙잡고 넣은 결과를 돌려준다.
final class HeldAgreementAPI: AgreementAPI, Sendable {
    private let result: Result<Void, APIError>
    private let gate: UploadGate?
    private let count = Mutex(0)

    init(_ result: Result<Void, APIError>, gate: UploadGate? = nil) {
        self.result = result
        self.gate = gate
    }

    var callCount: Int {
        count.withLock { $0 }
    }

    func confirmAgreements(_ agreements: Agreements) async throws {
        count.withLock { $0 += 1 }
        if let gate {
            await gate.wait()
        }
        try result.get()
    }
}

/// 취소 가짜를 붙인 `AppModel` 하나. 사용자 `LibraryFixtures.userA`로 로그인한 채, `GET /me`의 agreements가 null로 시작한다.
///
/// - 사진 큐 뿌리, 서재 캐시, `UserDefaults`는 테스트마다 새로. 끝나면 `tearDown()`을 부른다.
@MainActor
struct AgreementCancelHarness {
    let model: AppModel
    let tokenStore: InMemoryTokenStore
    let authAPI: CancelFakeAuthAPI
    let agreementAPI: HeldAgreementAPI
    let photoAPI: FakePhotoUploadAPI
    let uploader: FakeBackgroundUploader
    let urlOpener: FakeURLOpener
    let storage: TestDefaults
    let photoRoot: UploadQueueDirectory
    let cacheDirectory: TestDirectory

    init(
        agreementAPI: HeldAgreementAPI = HeldAgreementAPI(.success(())),
        logoutGate: UploadGate? = nil,
        photoRoot: UploadQueueDirectory = UploadQueueDirectory(),
        photoAPI: FakePhotoUploadAPI = FakePhotoUploadAPI()
    ) {
        let storage = TestDefaults()
        let defaults = storage.defaults
        let cacheDirectory = TestDirectory()
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        let authAPI = CancelFakeAuthAPI(tokenStore: tokenStore, gate: logoutGate)
        let uploader = FakeBackgroundUploader()
        let urlOpener = FakeURLOpener()
        self.storage = storage
        self.cacheDirectory = cacheDirectory
        self.photoRoot = photoRoot
        self.tokenStore = tokenStore
        self.authAPI = authAPI
        self.agreementAPI = agreementAPI
        self.photoAPI = photoAPI
        self.uploader = uploader
        self.urlOpener = urlOpener
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(
                .success(LaunchFixtures.config(agreements: AgreementFixtures.current))
            ),
            meAPI: FakeMeAPI(.success(Me(id: LibraryFixtures.userA, agreements: nil))),
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: urlOpener,
            agreementAPI: agreementAPI,
            libraryCache: LibraryCache(directory: cacheDirectory.url),
            authAPI: authAPI,
            deviceIdentity: DeviceIdentity(defaults: defaults),
            photoUploadAPI: photoAPI,
            backgroundUploader: uploader,
            photoRootDirectory: photoRoot.url
        )
    }

    func tearDown() {
        storage.tearDown()
        photoRoot.tearDown()
        cacheDirectory.tearDown()
    }

    /// 앱을 열어 동의 화면까지 가고, 그 화면 모델을 만든다.
    func openToAgreement() async -> AgreementModel {
        await model.start()
        return AgreementModel(appModel: model, urlOpener: urlOpener)
    }

    /// 이미 시작된 일이 더 일어날 틈을 준다. "0번"을 보기 전에 부른다.
    func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }

    /// 막아 둔 사진들의 등록을 풀고, 큐를 돌려 PUT과 완료 통보까지 마친다. 안 올라간 사진이 0장이 되면 true.
    func uploadAll(keys: [String]) async -> Bool {
        guard let queue = model.uploadQueue else { return false }
        for key in keys {
            photoAPI.failRegister(key: key, with: nil)
        }
        let clock = ContinuousClock()
        let deadline = clock.now + .seconds(2)
        while await queue.pendingCount() > 0 {
            if clock.now >= deadline { return false }
            await queue.trigger()
            for key in keys {
                uploader.finish(key: key)
                await model.uploadFinished(key: key, succeeded: true)
            }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }
}
