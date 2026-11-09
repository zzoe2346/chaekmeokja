import APIClient
import Foundation
import Synchronization
import UserNotifications

@testable import Chaekmeokja

/// 설정 화면의 알림 권한 테스트가 쓰는 가짜와 도우미.

/// 알림 권한 가짜. 상태를 바꿀 수 있고, 묻기에 넣은 답을 준다.
///
/// - 묻기에 허락하면 상태가 `authorized`, 거절하면 `denied`가 된다.
/// - 상태 읽기와 묻기를 센다.
final class SettingsPermissionFakeAuthorizer: NotificationAuthorizing {
    private struct State {
        var status: UNAuthorizationStatus
        var grants: Bool
        var statusCallCount = 0
        var requestCallCount = 0
    }

    private let state: Mutex<State>

    init(status: UNAuthorizationStatus, grants: Bool = true) {
        self.state = Mutex(State(status: status, grants: grants))
    }

    var statusCallCount: Int {
        state.withLock { $0.statusCallCount }
    }

    var requestCallCount: Int {
        state.withLock { $0.requestCallCount }
    }

    /// 기기 설정에서 권한을 바꾼 것처럼 상태를 바꾼다.
    func setStatus(_ status: UNAuthorizationStatus) {
        state.withLock { $0.status = status }
    }

    func authorizationStatus() async -> UNAuthorizationStatus {
        state.withLock { state in
            state.statusCallCount += 1
            return state.status
        }
    }

    func requestAuthorization() async throws -> Bool {
        state.withLock { state in
            state.requestCallCount += 1
            state.status = state.grants ? .authorized : .denied
            return state.grants
        }
    }
}

/// ④ 기기 등록 부르기 가짜. 부른 수만 센다.
///
/// 등록은 시스템이 나중에 답하는 부르기라 모델은 결과를 받지 않는다.
/// `failsLater`는 그 뒤 기기 등록(`PUT /me/devices/{deviceId}`)이 실패하는 상황을 뜻하고, 모델에는 보이지 않는다.
@MainActor
final class SettingsPermissionFakePush {
    private(set) var registerCount = 0
    let failsLater: Bool

    init(failsLater: Bool = false) {
        self.failsLater = failsLater
    }

    func register() {
        registerCount += 1
    }
}

enum SettingsPermissionFixtures {
    static let bannerText = "기기에서 알림이 꺼져 있어서 복습 알림을 보낼 수 없어요"

    /// 이 기기의 시간대 이름.
    static var deviceTimeZone: String {
        TimeZone.current.identifier
    }
}

/// 권한·등록 가짜를 붙인 `SettingsModel` 하나.
@MainActor
struct SettingsPermissionHarness {
    let model: SettingsModel
    let meAPI: FakeMeAPI
    let settingsAPI: FakeSettingsAPI
    let urlOpener: FakeURLOpener
    let authorizer: SettingsPermissionFakeAuthorizer
    let push: SettingsPermissionFakePush

    init(
        me: Me,
        settingsAPI: FakeSettingsAPI,
        authorizer: SettingsPermissionFakeAuthorizer,
        push: SettingsPermissionFakePush = SettingsPermissionFakePush()
    ) {
        self.meAPI = FakeMeAPI(.success(me))
        self.settingsAPI = settingsAPI
        self.urlOpener = FakeURLOpener()
        self.authorizer = authorizer
        self.push = push
        self.model = SettingsModel(
            meAPI: meAPI,
            urlOpener: urlOpener,
            settingsAPI: settingsAPI,
            notificationAuthorizer: authorizer,
            registerPush: { push.register() }
        )
    }

    /// `GET /me`가 `me`를 주는 화면을 만들고 불러온다.
    static func loaded(
        _ me: Me,
        settingsAPI: FakeSettingsAPI,
        authorizer: SettingsPermissionFakeAuthorizer,
        push: SettingsPermissionFakePush = SettingsPermissionFakePush()
    ) async -> SettingsPermissionHarness {
        let harness = SettingsPermissionHarness(me: me, settingsAPI: settingsAPI, authorizer: authorizer, push: push)
        await harness.model.load()
        return harness
    }
}
