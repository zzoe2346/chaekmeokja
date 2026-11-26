import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 계정 삭제(SET-05) 테스트가 쓰는 가짜와 도우미.

/// `AccountDeleteAPI` 가짜.
///
/// - `deleteAccount`는 받은 사유를 남기고, 넣은 결과를 차례로 돌려준다. 다 쓰면 마지막 결과를 다시 쓴다.
/// - `gate`를 주면 사유를 남긴 뒤 문이 열릴 때까지 붙잡는다.
/// - `discardTokens`는 수를 세고 `tokenStore`를 비운다(실제 `APIService`처럼 서버는 부르지 않는다).
final class FakeAccountDeleteAPI: AccountDeleteAPI, Sendable {
    private struct State {
        var results: [Result<Void, APIError>]
        var reasons: [DeletionReason?] = []
        var discardCount = 0
    }

    private let state: Mutex<State>
    private let tokenStore: (any TokenStore)?
    private let gate: UploadGate?

    init(
        results: [Result<Void, APIError>] = [.success(())],
        tokenStore: (any TokenStore)? = nil,
        gate: UploadGate? = nil
    ) {
        self.state = Mutex(State(results: results.isEmpty ? [.success(())] : results))
        self.tokenStore = tokenStore
        self.gate = gate
    }

    /// `deleteAccount`가 받은 사유, 받은 순서대로. 호출 수가 곧 `DELETE /me` 수다.
    var reasons: [DeletionReason?] {
        state.withLock { $0.reasons }
    }

    var discardCount: Int {
        state.withLock { $0.discardCount }
    }

    func deleteAccount(reason: DeletionReason?) async throws {
        let result = state.withLock { state -> Result<Void, APIError> in
            state.reasons.append(reason)
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        if let gate {
            await gate.wait()
        }
        try result.get()
    }

    func discardTokens() {
        state.withLock { $0.discardCount += 1 }
        tokenStore?.clear()
    }
}

/// `onDeleted`가 불린 수.
@MainActor
final class AccountDeleteCounter {
    private(set) var count = 0

    func record() {
        count += 1
    }
}

enum AccountDeleteFixtures {
    static let reasonText = "너무 바빠요"
    static let failedBanner = "계정을 지우지 못했어요. 다시 해 주세요"
    static let validationMessage = "사유가 너무 길어요"
    static let confirmBody = "남긴 문장, 찍은 사진, 해보기가 모두 지워져요. 지운 뒤에는 되돌릴 수 없어요"
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
    static let validation = APIError.server(status: 422, code: "VALIDATION_FAILED", message: validationMessage)

    static func config(deletionReasonMaxLength: Int? = nil) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            deletionReasonMaxLength: deletionReasonMaxLength
        )
    }
}

/// 계정 삭제 가짜를 붙인 `AppModel` 하나. 사용자 `LibraryFixtures.userA`로, 토큰을 가진 채 시작한다.
///
/// - 기기 ID "D1"을 따로 만든 `UserDefaults`에 넣어 둔다(삭제 뒤 기기 해제 0번을 보려고).
/// - `pendingPhotos`만큼 등록이 연결 실패로 남은 사진을 큐 폴더에 넣는다.
/// - 사진 큐 뿌리와 서재 캐시는 임시 폴더. 끝나면 `tearDown()`을 부른다.
@MainActor
struct AccountDeleteHarness {
    let model: AppModel
    let tokenStore: InMemoryTokenStore
    let authAPI: FakeAuthAPI
    let deleteAPI: FakeAccountDeleteAPI
    let unregisterAPI: LogoutFakeDeviceUnregisterAPI
    let registerer: DeviceRegisterFakeRegisterer
    let configStore: AppConfigStore
    let cache: LibraryCache
    let storage: TestDefaults
    let photoRoot: UploadQueueDirectory
    let cacheDirectory: TestDirectory
    /// 넣은 사진 폴더들.
    let photoDirectories: [URL]

    static func make(
        deleteResults: [Result<Void, APIError>] = [.success(())],
        pendingPhotos: Int = 3,
        config: AppConfig = AccountDeleteFixtures.config()
    ) async throws -> AccountDeleteHarness {
        let photoRoot = UploadQueueDirectory()
        let seeder = PhotoSeeder(root: photoRoot.url, userId: LibraryFixtures.userA, start: Date())
        let photoAPI = FakePhotoUploadAPI()
        var directories: [URL] = []
        for _ in 0..<pendingPhotos {
            let meta = try await seeder.captured(at: Date())
            photoAPI.failRegister(key: meta.key, with: UploadQueueFixtures.offline)
            directories.append(seeder.directory(meta.key))
        }
        return AccountDeleteHarness(
            deleteResults: deleteResults,
            config: config,
            photoRoot: photoRoot,
            photoAPI: photoAPI,
            photoDirectories: directories
        )
    }

    private init(
        deleteResults: [Result<Void, APIError>],
        config: AppConfig,
        photoRoot: UploadQueueDirectory,
        photoAPI: FakePhotoUploadAPI,
        photoDirectories: [URL]
    ) {
        let storage = TestDefaults()
        let defaults = storage.defaults
        defaults.set(SettingsLogoutFixtures.deviceId, forKey: "deviceId")
        let cacheDirectory = TestDirectory()
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        let authAPI = FakeAuthAPI(tokenStore: tokenStore)
        let deleteAPI = FakeAccountDeleteAPI(results: deleteResults, tokenStore: tokenStore)
        let unregisterAPI = LogoutFakeDeviceUnregisterAPI(
            result: .success(()),
            tokenStore: tokenStore,
            authAPI: authAPI,
            gate: nil
        )
        let registerer = DeviceRegisterFakeRegisterer()
        let configStore = AppConfigStore(defaults: defaults)
        let cache = LibraryCache(directory: cacheDirectory.url)
        self.storage = storage
        self.photoRoot = photoRoot
        self.cacheDirectory = cacheDirectory
        self.photoDirectories = photoDirectories
        self.tokenStore = tokenStore
        self.authAPI = authAPI
        self.deleteAPI = deleteAPI
        self.unregisterAPI = unregisterAPI
        self.registerer = registerer
        self.configStore = configStore
        self.cache = cache
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(config)),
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
            deviceUnregisterAPI: unregisterAPI,
            accountDeleteAPI: deleteAPI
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

    /// 넣은 사진 폴더 중 아직 기기에 남은 수.
    var remainingPhotoCount: Int {
        photoDirectories.filter { UploadCleanupFixtures.exists($0) }.count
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
