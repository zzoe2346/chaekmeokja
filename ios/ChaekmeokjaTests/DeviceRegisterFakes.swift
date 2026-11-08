import APIClient
import Foundation
import Synchronization
import UserNotifications

@testable import Chaekmeokja

/// 기기 등록 테스트가 쓰는 가짜와 도우미.

/// 알림 권한 가짜. 넣은 권한 상태를 돌려주고, 상태 읽기와 권한 묻기를 센다.
final class DeviceRegisterFakeAuthorizer: NotificationAuthorizing {
    private struct State {
        var status: UNAuthorizationStatus
        var statusCallCount = 0
        var requestCallCount = 0
    }

    private let state: Mutex<State>

    init(status: UNAuthorizationStatus) {
        self.state = Mutex(State(status: status))
    }

    var statusCallCount: Int {
        state.withLock { $0.statusCallCount }
    }

    var requestCallCount: Int {
        state.withLock { $0.requestCallCount }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        state.withLock { state in
            state.statusCallCount += 1
            return state.status
        }
    }

    func requestAuthorization() async throws -> Bool {
        state.withLock { $0.requestCallCount += 1 }
        return true
    }
}

/// 원격 알림 등록 가짜. 부른 수만 센다. 토큰은 테스트가 `AppModel`에 직접 넣는다.
@MainActor
final class DeviceRegisterFakeRegisterer: RemoteNotificationRegistering {
    private(set) var registerCount = 0
    private(set) var unregisterCount = 0

    func registerForRemoteNotifications() {
        registerCount += 1
    }

    func unregisterForRemoteNotifications() {
        unregisterCount += 1
    }
}

/// `register` 한 번의 입력.
struct DeviceRegisterCall: Sendable, Equatable {
    let deviceId: String
    let pushToken: String
    let appVersion: String
}

/// `PUT /me/devices/{deviceId}` 가짜. 넣은 결과를 차례로 돌려주고(하나 남으면 계속), 받은 호출을 남긴다.
final class DeviceRegisterFakeDevicesAPI: DevicesAPI {
    private struct State {
        var results: [Result<Void, APIError>]
        var calls: [DeviceRegisterCall] = []
    }

    private let state: Mutex<State>

    init(_ results: Result<Void, APIError>...) {
        self.state = Mutex(State(results: results.isEmpty ? [.success(())] : results))
    }

    /// 받은 호출, 받은 순서대로.
    var calls: [DeviceRegisterCall] {
        state.withLock { $0.calls }
    }

    func register(deviceId: String, pushToken: String, appVersion: String) async throws {
        let result = state.withLock { state in
            state.calls.append(DeviceRegisterCall(deviceId: deviceId, pushToken: pushToken, appVersion: appVersion))
            return state.results.count > 1 ? state.results.removeFirst() : state.results[0]
        }
        try result.get()
    }
}

enum DeviceRegisterFixtures {
    /// 토큰 바이트 `0xAB 0x01`. 소문자 16진수로 "ab01".
    static let token = Data([0xAB, 0x01])
    /// 다른 토큰 바이트 `0xCD 0x02`. 소문자 16진수로 "cd02".
    static let otherToken = Data([0xCD, 0x02])
    static let offline = APIError.network(.notConnectedToInternet)

    /// 앱 번들의 `CFBundleShortVersionString`.
    static var bundleVersion: String? {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    }
}

/// 기기 등록 가짜를 붙인 `AppModel` 하나.
///
/// - `GET /me`는 넣은 사용자를 차례로 준다(기본 `userA` 다음 `userB`). 로그인·로그아웃 가짜를 붙인다.
/// - 최소 버전은 "0.0.1"이라 번들 버전(0.1)으로도 막히지 않는다.
/// - `UserDefaults`와 서재 캐시 폴더는 따로 만든다. 끝나면 `tearDown()`을 부른다.
@MainActor
struct DeviceRegisterHarness {
    let model: AppModel
    let authorizer: DeviceRegisterFakeAuthorizer
    let registerer: DeviceRegisterFakeRegisterer
    let devicesAPI: DeviceRegisterFakeDevicesAPI
    let authAPI: FakeAuthAPI
    let tokenStore: InMemoryTokenStore
    let storage: TestDefaults
    let directory: TestDirectory

    init(
        status: UNAuthorizationStatus = .authorized,
        tokens: Tokens? = LaunchFixtures.tokens,
        users: [String] = [LibraryFixtures.userA, LibraryFixtures.userB],
        devicesAPI: DeviceRegisterFakeDevicesAPI = DeviceRegisterFakeDevicesAPI(),
        appVersion: String = "1.0.0"
    ) {
        let storage = TestDefaults()
        let directory = TestDirectory()
        let tokenStore = InMemoryTokenStore(tokens: tokens)
        let authorizer = DeviceRegisterFakeAuthorizer(status: status)
        let registerer = DeviceRegisterFakeRegisterer()
        let authAPI = FakeAuthAPI(tokenStore: tokenStore)
        let meAPI = DeviceRegisterFakeMeAPI(users: users)
        self.storage = storage
        self.directory = directory
        self.tokenStore = tokenStore
        self.authorizer = authorizer
        self.registerer = registerer
        self.devicesAPI = devicesAPI
        self.authAPI = authAPI
        self.model = AppModel(
            appVersion: appVersion,
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "0.0.1"))),
            meAPI: meAPI,
            configStore: AppConfigStore(defaults: storage.defaults),
            urlOpener: FakeURLOpener(),
            libraryCache: LibraryCache(directory: directory.url),
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            notificationAuthorizer: authorizer,
            remoteRegisterer: registerer,
            devicesAPI: devicesAPI,
            deviceIdentity: DeviceIdentity(defaults: storage.defaults)
        )
    }

    /// 이 기기의 `deviceId`(같은 `UserDefaults`를 읽는 새 인스턴스).
    var deviceId: String {
        DeviceIdentity(defaults: storage.defaults).deviceId
    }

    func tearDown() {
        storage.tearDown()
        directory.tearDown()
    }

    /// 조건이 맞을 때까지 기다린다(넉넉한 횟수만큼 양보).
    func waitUntil(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 1000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 이미 시작된 일이 더 일어날 틈을 준다. "0번 더"를 보기 전에 부른다.
    func settle() async {
        for _ in 0..<200 {
            await Task.yield()
        }
    }

    /// `.main` 진입 뒤 등록 확인이 끝날 때까지 기다린다(권한 상태를 읽은 뒤 틈을 준다).
    func waitForEnteredMain(statusCalls: Int = 1) async {
        await waitUntil { authorizer.statusCallCount >= statusCalls }
        await settle()
    }
}

/// `GET /me` 가짜. 넣은 사용자를 지금 약관 버전과 함께 차례로 주고, 하나 남으면 그것을 계속 준다.
final class DeviceRegisterFakeMeAPI: MeAPI {
    private let users: Mutex<[String]>

    init(users: [String]) {
        self.users = Mutex(users)
    }

    func me() async throws -> Me {
        let id = users.withLock { users in
            users.count > 1 ? users.removeFirst() : users[0]
        }
        return Me(id: id, agreements: LaunchFixtures.currentAgreements)
    }
}
