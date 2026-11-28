import UIKit
import UserNotifications

/// 알림 대리자. 누른 푸시를 `AppModel`로 넘긴다. `userInfo` 전체를 로그에 남기지 않는다.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    /// 앱이 앞에 있을 때 온 푸시를 보이는 방식. 카드를 저절로 열지 않는다.
    nonisolated static let foregroundPresentation: UNNotificationPresentationOptions = [.banner, .list, .sound]

    /// `ChaekmeokjaApp`이 만든 뒤 넣는다. 그 전에 온 탭(꺼진 앱을 푸시로 연 경우)은 넣을 때 넘긴다.
    @MainActor weak var appModel: AppModel? {
        didSet {
            guard let appModel, let route = pendingRoute else { return }
            pendingRoute = nil
            appModel.openReviewCard(highlightId: route.highlightId, reviewId: route.reviewId)
        }
    }
    @MainActor private var pendingRoute: ReviewCardRoute?

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    /// 백그라운드 PUT이 끝나 시스템이 앱을 깨움(CAP-04). 끝 알림은 `BackgroundURLSessionUploader`가 받는다.
    func application(
        _ application: UIApplication,
        handleEventsForBackgroundURLSession identifier: String,
        completionHandler: @escaping () -> Void
    ) {
        guard identifier == BackgroundURLSessionUploader.identifier else {
            completionHandler()
            return
        }
        nonisolated(unsafe) let completion = completionHandler
        BackgroundURLSessionUploader.shared.setSystemCompletion { completion() }
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        Task { @MainActor in await appModel?.didRegisterForRemoteNotifications(deviceToken: deviceToken) }
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        appModel?.didFailToRegisterForRemoteNotifications()
    }

    // async 모양이 아니라 completion handler 모양을 쓴다. nonisolated async 모양은 completion을 메인 스레드 밖에서 부르고,
    // 그러면 푸시로 앱을 열 때 UIKit이 "Call must be made on main thread"로 앱을 끈다(SEO-178). 둘 다 메인에서 부른다.

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping @Sendable (UNNotificationPresentationOptions) -> Void
    ) {
        Task { @MainActor in completionHandler(Self.foregroundPresentation) }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping @Sendable () -> Void
    ) {
        let route = ReviewCardRoute(userInfo: response.notification.request.content.userInfo)
        Task { @MainActor in
            defer { completionHandler() }
            guard let route else { return }
            guard let appModel else {
                pendingRoute = route
                return
            }
            appModel.openReviewCard(highlightId: route.highlightId, reviewId: route.reviewId)
        }
    }
}
