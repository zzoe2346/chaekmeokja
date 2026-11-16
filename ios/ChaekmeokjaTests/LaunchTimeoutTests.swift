import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

@Suite
@MainActor
struct LaunchTimeoutTests {
    @Test(
        "IOS-17 V1 /app-config가 답하지 않음, 둔 설정 없음 → 시계 5초 뒤 .launchFailed, GET /me 0번 / 4.9초에는 .launching. 대조군: 4초 뒤 200 → .signIn(토큰 없음)"
    )
    func appConfigTimeoutWithoutStoredConfigFails() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchTimeoutHarness(appConfigAPI: HeldAppConfigAPI(.hold), defaults: storage.defaults)

        harness.beginStart()
        await waitForAppConfigTimer(harness)

        await advance(harness, by: .milliseconds(4900))
        #expect(harness.model.state == .launching)

        await advance(harness, by: .milliseconds(100), until: { harness.startFinished })
        #expect(harness.model.state == .launchFailed)
        #expect(harness.meAPI.callCount == 0)

        // 대조군: 4초 뒤 200
        let answeredStorage = TestDefaults()
        defer { answeredStorage.tearDown() }
        let answered = LaunchTimeoutHarness(
            tokens: nil,
            appConfigAPI: HeldAppConfigAPI(.hold),
            defaults: answeredStorage.defaults
        )

        answered.beginStart()
        await waitForAppConfigTimer(answered)
        await advance(answered, by: .milliseconds(4000))
        #expect(answered.model.state == .launching)
        answered.appConfigAPI.release(.success(LaunchFixtures.config()))
        await waitUntil { answered.startFinished }

        #expect(answered.model.state == .signIn)
        #expect(answered.meAPI.callCount == 0)
        // 5초를 넘겨도 끝난 시작을 덮지 않는다
        await advance(answered, by: .milliseconds(2000))
        #expect(answered.model.state == .signIn)
    }

    @Test(
        "IOS-17 V2 /app-config가 답하지 않음, 둔 설정의 최소 버전이 앱보다 낮음, 토큰 있음 → 5초 뒤 GET /me 1번, 그 답(200, 두 버전 같음)으로 .main / 둔 설정의 최소 버전이 앱보다 높음 → 5초 뒤 .updateRequired, GET /me 0번"
    )
    func appConfigTimeoutUsesStoredConfig() async {
        // 둔 설정이 앱보다 낮음
        let lowerStorage = TestDefaults()
        defer { lowerStorage.tearDown() }
        AppConfigStore(defaults: lowerStorage.defaults)
            .saveConfig(LaunchFixtures.config(minSupportedVersion: "0.9.0"))
        let passed = LaunchTimeoutHarness(
            appVersion: "1.0.0",
            appConfigAPI: HeldAppConfigAPI(.hold),
            meAPI: HeldMeAPI(.answer(.success(LaunchFixtures.me(agreements: LaunchFixtures.currentAgreements)))),
            defaults: lowerStorage.defaults
        )

        passed.beginStart()
        await waitForAppConfigTimer(passed)
        await advance(passed, by: .milliseconds(4900))
        #expect(passed.model.state == .launching)
        #expect(passed.meAPI.callCount == 0)

        await advance(passed, by: .milliseconds(100), until: { passed.startFinished })
        #expect(passed.meAPI.callCount == 1)
        #expect(passed.model.state == .main)

        // 둔 설정이 앱보다 높음
        let higherStorage = TestDefaults()
        defer { higherStorage.tearDown() }
        AppConfigStore(defaults: higherStorage.defaults)
            .saveConfig(LaunchFixtures.config(minSupportedVersion: "2.0.0"))
        let blocked = LaunchTimeoutHarness(
            appVersion: "1.0.0",
            appConfigAPI: HeldAppConfigAPI(.hold),
            defaults: higherStorage.defaults
        )

        blocked.beginStart()
        await waitForAppConfigTimer(blocked)
        await advance(blocked, by: .milliseconds(4900))
        #expect(blocked.model.state == .launching)

        await advance(blocked, by: .milliseconds(100), until: { blocked.startFinished })
        #expect(blocked.model.state == .updateRequired)
        #expect(blocked.meAPI.callCount == 0)
    }

    @Test(
        "AUTH-02 V3 /app-config 200, GET /me가 답하지 않음, 둔 동의 버전이 지금과 같음 → 5초 뒤 .main, userID는 둔 값 / 둔 값이 옛 버전 → .launchFailed / 둔 값 없음 → .launchFailed. 대조군: GET /me 4초 뒤 200 → .main, userID는 받은 id"
    )
    func meTimeoutUsesConfirmedAgreements() async throws {
        let cases: [(Agreements?, AppState)] = [
            (LaunchFixtures.currentAgreements, .main),
            (LaunchTimeoutFixtures.oldAgreements, .launchFailed),
            (nil, .launchFailed),
        ]
        for (confirmed, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            let store = AppConfigStore(defaults: storage.defaults)
            if let confirmed {
                store.saveConfirmedAgreements(confirmed)
            }
            store.saveUserID(LaunchTimeoutFixtures.storedUserID)
            let harness = LaunchTimeoutHarness(
                appConfigAPI: HeldAppConfigAPI(.hold),
                meAPI: HeldMeAPI(.hold),
                defaults: storage.defaults
            )

            harness.beginStart()
            try await answerAppConfigThenWaitForMeTimer(harness)

            await advance(harness, by: .milliseconds(4900))
            #expect(harness.model.state == .launching)

            await advance(harness, by: .milliseconds(100), until: { harness.startFinished })
            #expect(harness.model.state == expected)
            if expected == .main {
                #expect(harness.model.userID == LaunchTimeoutFixtures.storedUserID)
            }
        }

        // 대조군: GET /me가 4초 뒤 200. 둔 값도 지금 버전이라 userID로 어느 길인지 가린다.
        let answeredStorage = TestDefaults()
        defer { answeredStorage.tearDown() }
        let answeredStore = AppConfigStore(defaults: answeredStorage.defaults)
        answeredStore.saveConfirmedAgreements(LaunchFixtures.currentAgreements)
        answeredStore.saveUserID(LaunchTimeoutFixtures.storedUserID)
        let answered = LaunchTimeoutHarness(
            appConfigAPI: HeldAppConfigAPI(.hold),
            meAPI: HeldMeAPI(.hold),
            defaults: answeredStorage.defaults
        )

        answered.beginStart()
        try await answerAppConfigThenWaitForMeTimer(answered)
        await advance(answered, by: .milliseconds(4000))
        #expect(answered.model.state == .launching)
        answered.meAPI.release(
            .success(Me(id: LaunchTimeoutFixtures.receivedUserID, agreements: LaunchFixtures.currentAgreements)))
        await waitUntil { answered.startFinished }

        #expect(answered.model.state == .main)
        #expect(answered.model.userID == LaunchTimeoutFixtures.receivedUserID)
        // 5초를 넘겨도 받은 답을 덮지 않는다
        await advance(answered, by: .milliseconds(2000))
        #expect(answered.model.state == .main)
        #expect(answered.model.userID == LaunchTimeoutFixtures.receivedUserID)
    }

    @Test(
        "IOS-17 V4 두 요청 모두 답하지 않음, 둔 설정과 같은 동의 버전 있음 → 시계 10초 뒤 .main / 9.9초에는 .launching"
    )
    func bothTimeoutsTogetherStayWithinTenSeconds() async {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        prepareStoredConfigAndAgreements(storage.defaults)
        let harness = LaunchTimeoutHarness(
            appConfigAPI: HeldAppConfigAPI(.hold),
            meAPI: HeldMeAPI(.hold),
            defaults: storage.defaults
        )

        harness.beginStart()
        await waitForAppConfigTimer(harness)
        await advance(harness, by: .milliseconds(5000))
        await waitForMeTimer(harness)
        #expect(harness.model.state == .launching)

        // 합 9.9초
        await advance(harness, by: .milliseconds(4900))
        #expect(harness.model.state == .launching)

        // 합 10초
        await advance(harness, by: .milliseconds(100), until: { harness.startFinished })
        #expect(harness.model.state == .main)
    }

    @Test(
        "IOS-17 V5 제한 시간에 걸린 /app-config와 GET /me 가짜가 각각 취소를 받는다(취소 받은 수 1). 대조군: 4초에 답한 요청은 취소를 받지 않는다(0)"
    )
    func timedOutRequestsAreCancelled() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        prepareStoredConfigAndAgreements(storage.defaults)
        let harness = LaunchTimeoutHarness(
            appConfigAPI: HeldAppConfigAPI(.hold),
            meAPI: HeldMeAPI(.hold),
            defaults: storage.defaults
        )

        harness.beginStart()
        await waitForAppConfigTimer(harness)
        await advance(harness, by: .milliseconds(5000))
        await waitForMeTimer(harness)
        await advance(harness, by: .milliseconds(5000), until: { harness.startFinished })
        try #require(harness.startFinished)

        #expect(harness.appConfigAPI.cancelCount == 1)
        #expect(harness.meAPI.cancelCount == 1)

        // 대조군: 둘 다 4초에 답함
        let answeredStorage = TestDefaults()
        defer { answeredStorage.tearDown() }
        let answered = LaunchTimeoutHarness(
            appConfigAPI: HeldAppConfigAPI(.hold),
            meAPI: HeldMeAPI(.hold),
            defaults: answeredStorage.defaults
        )

        answered.beginStart()
        await waitForAppConfigTimer(answered)
        await advance(answered, by: .milliseconds(4000))
        try #require(answered.appConfigAPI.release(.success(LaunchFixtures.config())))
        await waitForMeTimer(answered)
        await advance(answered, by: .milliseconds(4000))
        try #require(answered.meAPI.release(.success(LaunchFixtures.me(agreements: LaunchFixtures.currentAgreements))))
        await waitUntil { answered.startFinished }
        try #require(answered.startFinished)

        #expect(answered.model.state == .main)
        #expect(answered.appConfigAPI.cancelCount == 0)
        #expect(answered.meAPI.cancelCount == 0)
    }

    @Test("IOS-17 V6 제한 시간 뒤 \"다시 해 보기\"(start())에 /app-config 200 → 다음 단계로 감, /app-config 합 2번")
    func retryAfterTimeoutMovesOn() async throws {
        let storage = TestDefaults()
        defer { storage.tearDown() }
        let harness = LaunchTimeoutHarness(
            appConfigAPI: HeldAppConfigAPI(.hold, .answer(.success(LaunchFixtures.config()))),
            meAPI: HeldMeAPI(.answer(.success(LaunchFixtures.me(agreements: LaunchFixtures.currentAgreements)))),
            defaults: storage.defaults
        )

        harness.beginStart()
        await waitForAppConfigTimer(harness)
        await advance(harness, by: .milliseconds(5000), until: { harness.startFinished })
        try #require(harness.startFinished)
        #expect(harness.model.state == .launchFailed)

        // 다시 해 보기
        harness.beginStart()
        await waitUntil { harness.startFinished }

        #expect(harness.model.state == .main)
        #expect(harness.appConfigAPI.callCount == 2)
    }

    @Test("IOS-17 V8 업데이트 필요 → GET /me 0번, 설정 없음 실패 → GET /me 0번")
    func meIsNotCalledWhenLaunchStopsEarly() async {
        // 업데이트 필요
        let updateStorage = TestDefaults()
        defer { updateStorage.tearDown() }
        let update = LaunchHarness(
            appVersion: "1.1.9",
            appConfigAPI: FakeAppConfigAPI(.success(LaunchFixtures.config(minSupportedVersion: "1.2.0"))),
            defaults: updateStorage.defaults
        )

        await update.model.start()

        #expect(update.model.state == .updateRequired)
        #expect(update.meAPI.callCount == 0)

        // 설정 없음 실패
        let failedStorage = TestDefaults()
        defer { failedStorage.tearDown() }
        let failed = LaunchHarness(
            appVersion: "1.0.0",
            appConfigAPI: FakeAppConfigAPI(.failure(LaunchFixtures.offline)),
            defaults: failedStorage.defaults
        )

        await failed.model.start()

        #expect(failed.model.state == .launchFailed)
        #expect(failed.meAPI.callCount == 0)
    }

    @Test(
        "AUTH-02 V16 로그인 버튼(signIn()) 뒤 GET /me가 답하지 않음, 둔 동의 버전이 지금과 같음 → 시계 5초 뒤 .main / 4.9초에는 .signIn 그대로 / 둔 값 없음 → 5초 뒤 .launchFailed"
    )
    func signInMeTimeoutUsesConfirmedAgreements() async throws {
        let cases: [(Agreements?, AppState)] = [
            (LaunchFixtures.currentAgreements, .main),
            (nil, .launchFailed),
        ]
        for (confirmed, expected) in cases {
            let storage = TestDefaults()
            defer { storage.tearDown() }
            if let confirmed {
                AppConfigStore(defaults: storage.defaults).saveConfirmedAgreements(confirmed)
            }
            let harness = LaunchTimeoutHarness(
                tokens: nil,
                meAPI: HeldMeAPI(.hold),
                defaults: storage.defaults
            )
            harness.beginStart()
            await waitUntil { harness.startFinished }
            try #require(harness.model.state == .signIn)
            // 시작의 /app-config 타이머는 이미 끝났다. 그 뒤의 잠이 로그인 뒤 GET /me의 타이머다.
            let sleepsBeforeSignIn = harness.clock.sleepCallCount

            harness.beginSignIn()
            await waitUntil {
                harness.meAPI.waitingCount >= 1 && harness.clock.sleepCallCount > sleepsBeforeSignIn
            }
            try #require(harness.authAPI.loginCallCount == 1)
            try #require(harness.meAPI.waitingCount == 1)

            await advance(harness, by: .milliseconds(4900))
            #expect(harness.model.state == .signIn)

            await advance(harness, by: .milliseconds(100), until: { harness.signInFinished })
            #expect(harness.model.state == expected)
        }
    }

    // MARK: - 기다리기

    /// `condition`이 참이 될 때까지 틈을 준다. 답하지 않는 가짜에 걸려도 테스트가 멈추지 않게 횟수를 둔다.
    private func waitUntil(_ condition: () -> Bool) async {
        var tries = 0
        while !condition(), tries < 10_000 {
            tries += 1
            await Task.yield()
        }
    }

    /// 시계를 민 뒤 깨어난 작업이 돌 틈을 준다. `until`이 참이 되면 곧바로 멈춘다.
    private func advance(
        _ harness: LaunchTimeoutHarness,
        by duration: Duration,
        until condition: () -> Bool = { false }
    ) async {
        harness.clock.advance(by: duration)
        await waitUntil(condition)
    }

    /// 첫 `/app-config`가 멈추고 모델이 시계에 잠들 때까지 기다린다.
    private func waitForAppConfigTimer(_ harness: LaunchTimeoutHarness) async {
        await waitUntil { harness.appConfigAPI.waitingCount >= 1 && harness.clock.sleepCallCount >= 1 }
    }

    /// `/app-config`의 잠 다음으로 `GET /me`가 멈추고 모델이 두 번째로 잠들 때까지 기다린다.
    private func waitForMeTimer(_ harness: LaunchTimeoutHarness) async {
        await waitUntil { harness.meAPI.waitingCount >= 1 && harness.clock.sleepCallCount >= 2 }
    }

    /// 멈춘 `/app-config`에 곧바로(시계 0초) 200으로 답하고, `GET /me`의 타이머가 잠들 때까지 기다린다.
    private func answerAppConfigThenWaitForMeTimer(_ harness: LaunchTimeoutHarness) async throws {
        await waitForAppConfigTimer(harness)
        try #require(harness.appConfigAPI.release(.success(LaunchFixtures.config())))
        await waitForMeTimer(harness)
        try #require(harness.meAPI.waitingCount == 1)
    }

    /// 기기에 지금 설정과 같은 버전의 동의 기록을 둔다(연결이 없어도 서재로 갈 수 있는 사용자).
    private func prepareStoredConfigAndAgreements(_ defaults: UserDefaults) {
        let store = AppConfigStore(defaults: defaults)
        store.saveConfig(LaunchFixtures.config())
        store.saveConfirmedAgreements(LaunchFixtures.currentAgreements)
        store.saveUserID(LaunchTimeoutFixtures.storedUserID)
    }
}
