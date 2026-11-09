import UserNotifications

/// 알림 권한 판단. S17 알림 켜기와 S11 알림 묻기가 같이 쓴다(SET-01, ACT-06).
enum NotificationPermission {
    /// 묻지 않은 권한이면 한 번 묻는다. 허락(provisional·ephemeral 포함)이면 true, 거절이면 false.
    @MainActor
    static func granted(_ authorizer: any NotificationAuthorizing) async -> Bool {
        switch await authorizer.authorizationStatus() {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined:
            return (try? await authorizer.requestAuthorization()) ?? false
        case .denied:
            return false
        @unknown default:
            return false
        }
    }
}
