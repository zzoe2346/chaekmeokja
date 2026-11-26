import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 로그아웃(SET-04) 테스트가 쓰는 가짜와 도우미.

/// `DELETE /me/devices/{deviceId}` 한 번의 입력과 그때의 앱 상태.
struct LogoutUnregisterCall: Sendable, Equatable {
    let deviceId: String
    /// 불릴 때 토큰 저장소의 토큰. 해제 요청의 인증 헤더가 된다.
    let tokensAtCall: Tokens?
    /// 불릴 때까지 `POST /auth/logout`을 부른 수.
    let logoutCountAtCall: Int
}

/// `DELETE /me/devices/{deviceId}` 가짜. 넣은 결과를 늘 돌려주고, 받은 호출을 남긴다.
///
/// - `gate`를 주면 호출을 기록한 뒤 문이 열릴 때까지 붙잡는다.
final class LogoutFakeDeviceUnregisterAPI: DeviceUnregisterAPI, Sendable {
    private let result: Result<Void, APIError>
    private let tokenStore: any TokenStore
    private let authAPI: FakeAuthAPI
    private let gate: UploadGate?
    private let recorded = Mutex<[LogoutUnregisterCall]>([])

    init(
        result: Result<Void, APIError>,
        tokenStore: any TokenStore,
        authAPI: FakeAuthAPI,
        gate: UploadGate?
    ) {
        self.result = result
        self.tokenStore = tokenStore
        self.authAPI = authAPI
        self.gate = gate
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [LogoutUnregisterCall] {
        recorded.withLock { $0 }
    }

    func unregisterDevice(id: String) async throws {
        let call = LogoutUnregisterCall(
            deviceId: id,
            tokensAtCall: tokenStore.load(),
            logoutCountAtCall: authAPI.logoutCallCount
        )
        recorded.withLock { $0.append(call) }
        if let gate {
            await gate.wait()
        }
        try result.get()
    }
}

enum SettingsLogoutFixtures {
    static let deviceId = "D1"
    static let offline = APIError.network(.notConnectedToInternet)
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
}

/// 로그아웃 가짜를 모두 붙인 `AppModel` 하나. 사용자 `LibraryFixtures.userA`로, 토큰을 가진 채 시작한다.
///
/// - `deviceId`가 있으면 따로 만든 `UserDefaults`에 키 "deviceId"로 미리 넣는다. nil이면 그 키가 없다.
/// - 사진 큐 뿌리와 서재 캐시는 임시 폴더. 끝나면 `tearDown()`을 부른다.
@MainActor
struct SettingsLogoutHarness {
    let model: AppModel
    let tokenStore: InMemoryTokenStore
    let authAPI: FakeAuthAPI
    let unregisterAPI: LogoutFakeDeviceUnregisterAPI
    let registerer: DeviceRegisterFakeRegisterer
    let photoAPI: FakePhotoUploadAPI
    let configStore: AppConfigStore
    let cache: LibraryCache
    let storage: TestDefaults
    let photoRoot: UploadQueueDirectory
    let cacheDirectory: TestDirectory

    init(
        deviceId: String? = SettingsLogoutFixtures.deviceId,
        unregisterResult: Result<Void, APIError> = .success(()),
        gate: UploadGate? = nil,
        photoRoot: UploadQueueDirectory = UploadQueueDirectory(),
        photoAPI: FakePhotoUploadAPI = FakePhotoUploadAPI()
    ) {
        let storage = TestDefaults()
        let defaults = storage.defaults
        if let deviceId {
            defaults.set(deviceId, forKey: "deviceId")
        }
        let cacheDirectory = TestDirectory()
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        let authAPI = FakeAuthAPI(tokenStore: tokenStore)
        let unregisterAPI = LogoutFakeDeviceUnregisterAPI(
            result: unregisterResult,
            tokenStore: tokenStore,
            authAPI: authAPI,
            gate: gate
        )
        let registerer = DeviceRegisterFakeRegisterer()
        let configStore = AppConfigStore(defaults: defaults)
        let cache = LibraryCache(directory: cacheDirectory.url)
        self.storage = storage
        self.photoRoot = photoRoot
        self.cacheDirectory = cacheDirectory
        self.tokenStore = tokenStore
        self.authAPI = authAPI
        self.unregisterAPI = unregisterAPI
        self.registerer = registerer
        self.photoAPI = photoAPI
        self.configStore = configStore
        self.cache = cache
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config())),
            meAPI: FakeMeAPI(
                .success(Me(id: LibraryFixtures.userA, agreements: LaunchFixtures.currentAgreements))
            ),
            configStore: configStore,
            urlOpener: FakeURLOpener(),
            libraryCache: cache,
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            remoteRegisterer: registerer,
            deviceIdentity: DeviceIdentity(defaults: defaults),
            photoUploadAPI: photoAPI,
            backgroundUploader: FakeBackgroundUploader(),
            photoRootDirectory: photoRoot.url,
            deviceUnregisterAPI: unregisterAPI
        )
    }

    func tearDown() {
        storage.tearDown()
        photoRoot.tearDown()
        cacheDirectory.tearDown()
    }

    /// 이 사용자의 서재 캐시 파일 주소.
    var libraryCacheFile: URL {
        cache.fileURL(userID: LibraryFixtures.userA)
    }

    /// 서재를 한 번 불러와 캐시 파일을 남긴다.
    func fillLibraryCache() async {
        let library = LibraryModel(
            libraryAPI: FakeLibraryAPI(.success(LibraryFixtures.full())),
            cache: cache,
            userID: LibraryFixtures.userA,
            store: model.dataStore
        )
        await library.onAppear()
    }

    /// 이미 시작된 일이 더 일어날 틈을 준다. "0번 더"를 보기 전에 부른다.
    func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }
}
