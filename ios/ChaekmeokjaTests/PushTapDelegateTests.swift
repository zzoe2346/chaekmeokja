import Foundation
import Testing
import UserNotifications

@testable import Chaekmeokja

/// 푸시 탭이 시스템 길(`UNUserNotificationCenterDelegate`의 ObjC 진입점)로 `AppDelegate`에 들어올 때를 본다.
/// UIKit은 completion handler가 메인 스레드에서 불리길 기대한다. 메인 밖에서 부르면 알림으로 앱을 열 때 abort한다.
@Suite
@MainActor
struct PushTapDelegateTests {
    @Test(
        "SEO-178 앱이 꺼진 상태(appModel 없음)에서 { highlightId: \"hl_1\", reviewId: \"rv_1\" } 푸시 누름 → completion handler가 메인 스레드에서 불림, 그 뒤 appModel을 넣고 .main → reviewCard hl_1·rv_1, GET /highlights/hl_1 1번. 대조군: { highlightId: \"abc\" } → completion 메인, .main이 돼도 reviewCard nil",
        .timeLimit(.minutes(1))
    )
    func coldLaunchTapOpensCardAfterAppModel() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        let delegate = AppDelegate()

        let completedOnMain = try await PushTap.tap(delegate, userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])

        #expect(completedOnMain)
        try #require(app.model.state == .launching)
        delegate.appModel = app.model
        await app.model.start()

        #expect(app.model.state == .main)
        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_1")
        #expect(card.reviewId == "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        await ReviewCardWait.settle()
        #expect(app.detailAPI.detailIDs == ["hl_1"])

        // 대조군: hl_가 아닌 highlightId → 앱만 열리고 카드 없음
        let controlStorage = TestDefaults()
        defer { controlStorage.tearDown() }
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = ReviewCardAppHarness(defaults: controlStorage.defaults, directory: controlDirectory.url)
        let controlDelegate = AppDelegate()

        let controlCompletedOnMain = try await PushTap.tap(controlDelegate, userInfo: ["highlightId": "abc"])

        #expect(controlCompletedOnMain)
        controlDelegate.appModel = control.model
        await control.model.start()

        #expect(control.model.state == .main)
        #expect(control.model.reviewCard == nil)
        await ReviewCardWait.settle()
        #expect(control.model.reviewCard == nil)
        #expect(control.detailAPI.detailIDs.isEmpty)
    }

    @Test(
        "SEO-178 앱이 뒤에 떠 있는 .main에서 { highlightId: \"hl_1\", reviewId: \"rv_1\" } 푸시 누름 → completion handler가 메인 스레드에서 불림, reviewCard hl_1·rv_1. 대조군: { highlightId: \"abc\" } → completion 메인, reviewCard nil / .signIn에서 hl_1 누름 → completion 메인, reviewCard nil, state .signIn",
        .timeLimit(.minutes(1))
    )
    func backgroundTapOpensCardOnlyWhenSignedIn() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        let delegate = AppDelegate()
        delegate.appModel = app.model
        await app.model.start()
        try #require(app.model.state == .main)
        try #require(app.model.reviewCard == nil)

        let completedOnMain = try await PushTap.tap(delegate, userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])

        #expect(completedOnMain)
        #expect(app.model.state == .main)
        let card = try #require(app.model.reviewCard)
        #expect(card.highlightId == "hl_1")
        #expect(card.reviewId == "rv_1")
        await ReviewCardWait.cardLoaded(app.model)
        #expect(app.detailAPI.detailIDs == ["hl_1"])

        // 대조군: hl_가 아닌 highlightId → 카드 없음
        let otherStorage = TestDefaults()
        defer { otherStorage.tearDown() }
        let otherDirectory = TestDirectory()
        defer { otherDirectory.tearDown() }
        let other = ReviewCardAppHarness(defaults: otherStorage.defaults, directory: otherDirectory.url)
        let otherDelegate = AppDelegate()
        otherDelegate.appModel = other.model
        await other.model.start()
        try #require(other.model.state == .main)

        let otherCompletedOnMain = try await PushTap.tap(otherDelegate, userInfo: ["highlightId": "abc"])

        #expect(otherCompletedOnMain)
        #expect(other.model.state == .main)
        #expect(other.model.reviewCard == nil)
        await ReviewCardWait.settle()
        #expect(other.model.reviewCard == nil)
        #expect(other.detailAPI.detailIDs.isEmpty)

        // 대조군: 로그인 전(.signIn)에 누름 → 카드 없이 로그인 화면
        let signInStorage = TestDefaults()
        defer { signInStorage.tearDown() }
        let signInDirectory = TestDirectory()
        defer { signInDirectory.tearDown() }
        let signedOut = ReviewCardAppHarness(
            tokens: nil,
            defaults: signInStorage.defaults,
            directory: signInDirectory.url
        )
        let signedOutDelegate = AppDelegate()
        signedOutDelegate.appModel = signedOut.model
        await signedOut.model.start()
        try #require(signedOut.model.state == .signIn)

        let signedOutCompletedOnMain = try await PushTap.tap(
            signedOutDelegate,
            userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"]
        )

        #expect(signedOutCompletedOnMain)
        #expect(signedOut.model.state == .signIn)
        #expect(signedOut.model.reviewCard == nil)
        #expect(signedOut.model.pendingReviewCard == nil)
        await ReviewCardWait.settle()
        #expect(signedOut.model.reviewCard == nil)
        #expect(signedOut.detailAPI.detailIDs.isEmpty)
    }

    @Test(
        "SEO-178 앱이 앞에 있는 .main에서 { highlightId: \"hl_1\" } 푸시가 옴(willPresent) → completion handler가 메인 스레드에서 [.banner, .list, .sound]로 불림, reviewCard nil",
        .timeLimit(.minutes(1))
    )
    func foregroundPushCompletesOnMainWithoutOpening() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let app = ReviewCardAppHarness(defaults: storage.defaults, directory: directory.url)
        let delegate = AppDelegate()
        delegate.appModel = app.model
        await app.model.start()
        try #require(app.model.state == .main)

        let presented = try await PushTap.present(delegate, userInfo: ["highlightId": "hl_1", "reviewId": "rv_1"])

        #expect(presented.onMain)
        #expect(presented.options == [.banner, .list, .sound])
        await ReviewCardWait.settle()
        #expect(app.model.reviewCard == nil)
        #expect(app.model.pendingReviewCard == nil)
        #expect(app.detailAPI.detailIDs.isEmpty)
    }
}

/// 시스템처럼 알림 대리자의 ObjC 진입점(completion handler 모양)을 메인 스레드에서 부른다.
/// `UNNotification`·`UNNotificationResponse`는 공개 init이 없어 키드 아카이버로 만든다.
@MainActor
private enum PushTap {
    /// 푸시를 누른다. completion handler가 불린 스레드가 메인이었는지 돌려준다.
    static func tap(_ delegate: AppDelegate, userInfo: [AnyHashable: Any]) async throws -> Bool {
        let response = try response(userInfo: userInfo)
        let center = UNUserNotificationCenter.current()
        let target: any UNUserNotificationCenterDelegate = delegate
        return await withCheckedContinuation { continuation in
            target.userNotificationCenter?(center, didReceive: response) {
                continuation.resume(returning: Thread.isMainThread)
            }
        }
    }

    /// 앱이 앞에 있을 때 푸시가 온다. 돌려받은 보이는 방식과, completion handler가 메인에서 불렸는지 돌려준다.
    static func present(
        _ delegate: AppDelegate,
        userInfo: [AnyHashable: Any]
    ) async throws -> (options: UNNotificationPresentationOptions, onMain: Bool) {
        let notification = try notification(userInfo: userInfo)
        let center = UNUserNotificationCenter.current()
        let target: any UNUserNotificationCenterDelegate = delegate
        return await withCheckedContinuation { continuation in
            target.userNotificationCenter?(center, willPresent: notification) { options in
                continuation.resume(returning: (options: options, onMain: Thread.isMainThread))
            }
        }
    }

    static func notification(userInfo: [AnyHashable: Any]) throws -> UNNotification {
        let content = UNMutableNotificationContent()
        content.userInfo = userInfo
        let request = UNNotificationRequest(identifier: "push-tap-test", content: content, trigger: nil)
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(request, forKey: "request")
        archiver.encode(Date(), forKey: "date")
        archiver.finishEncoding()
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        return try #require(UNNotification(coder: unarchiver))
    }

    static func response(userInfo: [AnyHashable: Any]) throws -> UNNotificationResponse {
        let archiver = NSKeyedArchiver(requiringSecureCoding: false)
        archiver.encode(try notification(userInfo: userInfo), forKey: "notification")
        archiver.encode(UNNotificationDefaultActionIdentifier, forKey: "actionIdentifier")
        archiver.finishEncoding()
        let unarchiver = try NSKeyedUnarchiver(forReadingFrom: archiver.encodedData)
        unarchiver.requiresSecureCoding = false
        return try #require(UNNotificationResponse(coder: unarchiver))
    }
}
