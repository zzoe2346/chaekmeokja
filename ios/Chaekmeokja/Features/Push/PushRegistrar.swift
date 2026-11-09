import APIClient
import Foundation
import UIKit
import UserNotifications

/// 알림 권한을 읽고 묻는 시스템 자리. 이 폴더는 읽기만 하고, 묻기는 ③·⑤가 부른다.
protocol NotificationAuthorizing: Sendable {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async throws -> Bool
}

/// 원격 알림 등록과 해제의 시스템 자리. 해제는 ⑤(로그아웃)가 부른다.
@MainActor
protocol RemoteNotificationRegistering {
    func registerForRemoteNotifications()
    func unregisterForRemoteNotifications()
}

/// 이 기기의 `deviceId`. 처음 읽을 때 UUID를 만들어 둔다. 다시 설치하면 새 값이다.
struct DeviceIdentity {
    private static let key = "deviceId"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    /// 저장된 값. 아직 만든 적이 없으면 nil(만들지 않는다).
    var savedDeviceId: String? {
        defaults.string(forKey: Self.key)
    }

    var deviceId: String {
        if let saved = defaults.string(forKey: Self.key) {
            return saved
        }
        let created = UUID().uuidString
        defaults.set(created, forKey: Self.key)
        return created
    }
}

/// 푸시 토큰을 서버에 등록한다(RVW-01). 토큰은 로그·설명에 남기지 않는다. (위험: 데이터노출)
@MainActor
final class PushRegistrar {
    private let authorizer: any NotificationAuthorizing
    private let registerer: any RemoteNotificationRegistering
    private let devicesAPI: any DevicesAPI
    private let deviceIdentity: DeviceIdentity
    private let appVersion: String
    /// 앱이 `.main`인지. `AppModel`이 상태가 바뀔 때 넣는다.
    var isMain = false
    /// `.main` 전에 받은 토큰. `.main`이 되면 보낸다.
    private var heldToken: String?
    /// 이번 실행에서 보내다 실패한 토큰. 다시 보내지 않는다(다음 실행, 다음 토큰).
    private var failedTokens: Set<String> = []

    init(
        authorizer: any NotificationAuthorizing,
        registerer: any RemoteNotificationRegistering,
        devicesAPI: any DevicesAPI,
        deviceIdentity: DeviceIdentity,
        appVersion: String
    ) {
        self.authorizer = authorizer
        self.registerer = registerer
        self.devicesAPI = devicesAPI
        self.deviceIdentity = deviceIdentity
        self.appVersion = appVersion
    }

    /// 권한이 있으면 원격 등록을 한다. 권한을 묻지 않는다.
    func registerIfAuthorized() async {
        switch await authorizer.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            registerer.registerForRemoteNotifications()
        case .denied, .notDetermined:
            break
        @unknown default:
            break
        }
    }

    /// 이 기기의 `deviceId`(만들지 않고 읽기). 로그아웃이 기기를 해제할 때 쓴다.
    var savedDeviceId: String? { deviceIdentity.savedDeviceId }

    /// 로그아웃·토큰 끊김. 이 기기의 푸시 토큰을 무효로 만든다(서버 응답과 상관없이). (위험: 데이터노출)
    func unregisterRemote() {
        registerer.unregisterForRemoteNotifications()
    }

    /// 설정 화면이 권한을 받은 뒤. 권한을 다시 읽지 않고 원격 등록을 한다.
    func registerAfterPermission() {
        registerer.registerForRemoteNotifications()
    }

    /// `.main`이 될 때마다. 원격 등록을 하고, 들고 있던 토큰을 보낸다.
    func enteredMain() async {
        if let token = heldToken {
            heldToken = nil
            await send(token)
        }
        await registerIfAuthorized()
    }

    /// `didRegisterForRemoteNotificationsWithDeviceToken`.
    func didRegister(deviceToken: Data) async {
        let token = deviceToken.map { String(format: "%02x", $0) }.joined()
        guard isMain else {
            heldToken = token
            return
        }
        await send(token)
    }

    /// `didFailToRegisterForRemoteNotificationsWithError`. 무시한다.
    func didFailToRegister() {}

    private func send(_ token: String) async {
        guard !failedTokens.contains(token) else { return }
        let devicesAPI = devicesAPI
        let deviceId = deviceIdentity.deviceId
        let appVersion = appVersion
        let result = await Task {
            try await devicesAPI.register(deviceId: deviceId, pushToken: token, appVersion: appVersion)
        }.result
        if case .failure = result {
            failedTokens.insert(token)
        }
    }
}

/// 시스템 알림 권한.
struct SystemNotificationAuthorizer: NotificationAuthorizing {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async throws -> Bool {
        try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }
}

/// 시스템 원격 알림 등록.
struct SystemRemoteNotificationRegisterer: RemoteNotificationRegistering {
    func registerForRemoteNotifications() {
        UIApplication.shared.registerForRemoteNotifications()
    }

    func unregisterForRemoteNotifications() {
        UIApplication.shared.unregisterForRemoteNotifications()
    }
}

/// 권한 자리가 없는 곳(미리 보기, 다른 화면만 보는 테스트). 늘 권한 없음.
struct NoNotificationAuthorizer: NotificationAuthorizing {
    func authorizationStatus() async -> UNAuthorizationStatus { .notDetermined }
    func requestAuthorization() async throws -> Bool { false }
}

struct NoRemoteNotificationRegisterer: RemoteNotificationRegistering {
    func registerForRemoteNotifications() {}
    func unregisterForRemoteNotifications() {}
}

struct NoDevicesAPI: DevicesAPI {
    func register(deviceId: String, pushToken: String, appVersion: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}

struct NoDeviceUnregisterAPI: DeviceUnregisterAPI {
    func unregisterDevice(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }
}
