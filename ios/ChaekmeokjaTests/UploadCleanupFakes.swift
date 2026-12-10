import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 기기 사진 지우기·로그아웃 테스트가 쓰는 가짜와 도우미.

/// 큐 init의 `now`로 넘기는 시계. 사진을 넣는 사이에 시각을 바꾼다.
final class CleanupClock: Sendable {
    private let date: Mutex<Date>

    init(_ date: Date) {
        self.date = Mutex(date)
    }

    var now: Date {
        date.withLock { $0 }
    }

    func set(_ next: Date) {
        date.withLock { $0 = next }
    }
}

/// 한 사용자 폴더에 사진을 원하는 상태와 시각으로 넣는다. 시계를 그 시각으로 옮긴 뒤 큐로 넣고 올린다.
struct PhotoSeeder {
    let root: URL
    let userId: String
    let clock: CleanupClock
    let api = FakePhotoUploadAPI()
    let uploader = FakeBackgroundUploader()
    let queue: UploadQueue

    init(root: URL, userId: String = UploadQueueFixtures.userId, start: Date = UploadQueueFixtures.now) {
        self.root = root
        self.userId = userId
        let clock = CleanupClock(start)
        self.clock = clock
        self.queue = UploadQueue(
            rootDirectory: root,
            userId: userId,
            api: api,
            uploader: uploader,
            now: { clock.now }
        )
    }

    /// `Photos/<userId>/<key>` 폴더.
    func directory(_ key: String) -> URL {
        root.appendingPathComponent("Photos", isDirectory: true)
            .appendingPathComponent(userId, isDirectory: true)
            .appendingPathComponent(key, isDirectory: true)
    }

    /// 그 시각에 찍고 등록·PUT·완료 통보까지 마친 `uploaded` 사진. `uploadedAt`이 그 시각.
    func uploaded(at date: Date, jpeg: Data = UploadQueueFixtures.jpeg) async throws -> PhotoMeta {
        clock.set(date)
        let meta = try await queue.enqueue(sessionId: "se_1", jpeg: jpeg, shotOrder: 1, blurScore: 0.8)
        await queue.trigger()
        uploader.finish(key: meta.key)
        await queue.uploadFinished(key: meta.key, succeeded: true)
        return try await item(meta.key, in: .uploaded)
    }

    /// 그 시각에 찍고 등록이 연결 실패로 남은 `captured` 사진.
    func captured(at date: Date) async throws -> PhotoMeta {
        clock.set(date)
        let meta = try await queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        api.failRegister(key: meta.key, with: UploadQueueFixtures.offline)
        return try await item(meta.key, in: .captured)
    }

    /// 그 시각에 찍고 PUT을 시스템에 맡긴 `put` 사진.
    func put(at date: Date) async throws -> PhotoMeta {
        clock.set(date)
        let meta = try await queue.enqueue(
            sessionId: "se_1", jpeg: UploadQueueFixtures.jpeg, shotOrder: 1, blurScore: 0.8)
        await queue.trigger()
        return try await item(meta.key, in: .put)
    }

    /// 그 시각에 찍고 등록까지 마친 사진. 디스크의 `state`만 `registered`로 둔다(PUT을 맡기기 전에 앱이 꺼진 것처럼).
    func registered(at date: Date) async throws -> PhotoMeta {
        let meta = try await put(at: date)
        try UploadQueueFixtures.rewriteState(in: directory(meta.key), to: "registered")
        return meta
    }

    private func item(_ key: String, in state: UploadState) async throws -> PhotoMeta {
        guard let meta = await queue.items().first(where: { $0.key == key }), meta.state == state else {
            throw CocoaError(.fileReadUnknown)
        }
        return meta
    }
}

enum UploadCleanupFixtures {
    static let userA = UploadQueueFixtures.userId
    static let userB = "usr_B222"
    static let day: TimeInterval = 86_400

    /// 그 사진 폴더에 `photo.jpg`가 있나.
    static func hasPhoto(in directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent("photo.jpg").path)
    }

    /// 그 폴더가 있나.
    static func exists(_ directory: URL) -> Bool {
        FileManager.default.fileExists(atPath: directory.path)
    }

    static func me(_ id: String) -> Me {
        Me(id: id, agreements: LaunchFixtures.currentAgreements)
    }

    static func config(localPhotoCacheDays: Int? = nil, localPhotoCacheMB: Int? = nil) -> AppConfig {
        AppConfig(
            minSupportedVersion: "1.0.0",
            agreements: LaunchFixtures.currentAgreements,
            bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100,
            localPhotoCacheDays: localPhotoCacheDays,
            localPhotoCacheMB: localPhotoCacheMB
        )
    }

    /// 그 킬로바이트(1KB = 1024바이트)의 JPEG 대신 쓰는 바이트.
    static func jpeg(kilobytes: Int) -> Data {
        Data([0xFF, 0xD8]) + Data(repeating: 0x5A, count: kilobytes * 1024 - 4) + Data([0xFF, 0xD9])
    }
}

/// 사진 폴더와 업로드 가짜를 붙인 `AppModel` 하나. 토큰을 가진 채 시작한다.
@MainActor
struct UploadSignOutHarness {
    let model: AppModel
    let tokenStore: InMemoryTokenStore
    let authAPI: FakeAuthAPI
    let meAPI: FakeMeAPI
    let photoAPI: FakePhotoUploadAPI
    let uploader: FakeBackgroundUploader

    init(
        root: URL,
        meAPI: FakeMeAPI,
        config: AppConfig = UploadCleanupFixtures.config(),
        photoAPI: FakePhotoUploadAPI = FakePhotoUploadAPI(),
        uploader: FakeBackgroundUploader = FakeBackgroundUploader(),
        defaults: UserDefaults
    ) {
        let tokenStore = InMemoryTokenStore(tokens: LaunchFixtures.tokens)
        self.tokenStore = tokenStore
        self.meAPI = meAPI
        self.photoAPI = photoAPI
        self.uploader = uploader
        let authAPI = FakeAuthAPI(tokenStore: tokenStore)
        self.authAPI = authAPI
        self.model = AppModel(
            appVersion: "1.0.0",
            tokenStore: tokenStore,
            appConfigAPI: FakeAppConfigAPI(.success(config)),
            meAPI: meAPI,
            configStore: AppConfigStore(defaults: defaults),
            urlOpener: FakeURLOpener(),
            authAPI: authAPI,
            appleSignIn: AppleSignIn(authorizer: FakeAppleAuthorizer(.success(SignInFixtures.authorization))),
            photoUploadAPI: photoAPI,
            backgroundUploader: uploader,
            photoRootDirectory: root
        )
    }

    /// `AuthEvent.loggedOut` 뒤 S01에서 다시 로그인한다. `APIService`처럼 이벤트 때 토큰은 이미 지워져 있다.
    func signInAgain() async throws {
        tokenStore.clear()
        try await model.signIn()
    }
}

@MainActor
enum UploadCleanupWaiting {
    /// `condition`이 참이 될 때까지 기다린다. 시간 안에 참이 되면 true.
    /// 쓰는 곳은 모두 "결국 참이 된다"를 본다. 전체 실행에서는 테스트가 함께 돌아 혼자 0.1초인 일이 몇 초 걸리니,
    /// 한도는 일이 늦는 것이 아니라 영영 안 오는 것만 잡게 넉넉히 둔다(CI에서 2초 한도가 CAP-05 V42를 깨뜨림).
    static func until(timeout: Duration = .seconds(30), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }
}
