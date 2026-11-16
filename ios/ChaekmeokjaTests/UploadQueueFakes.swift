import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 업로드 큐 테스트가 쓰는 가짜와 도우미.

/// 테스트마다 새로 만드는 큐 뿌리 폴더.
struct UploadQueueDirectory {
    let url = FileManager.default.temporaryDirectory
        .appendingPathComponent("upload-queue-\(UUID().uuidString)", isDirectory: true)

    func tearDown() {
        try? FileManager.default.removeItem(at: url)
    }

    /// `Photos/<userId>` 폴더.
    func userDirectory(_ userId: String = UploadQueueFixtures.userId) -> URL {
        url.appendingPathComponent("Photos", isDirectory: true)
            .appendingPathComponent(userId, isDirectory: true)
    }
}

/// 열기 전까지 들어온 호출을 붙잡아 두는 문. 열면 기다리던 호출과 그 뒤 호출이 모두 지나간다.
///
/// 테스트는 `arrival()`로 "호출이 문에 섰다"를 기다린다. 시계로 기다리면 전체 실행의 부하에서 한도를 넘는다
/// (2026-11-17, CAP-01 V20).
final class UploadGate: Sendable {
    private struct State {
        var isOpen = false
        var arrivals = 0
        var waiters: [CheckedContinuation<Void, Never>] = []
        var arrivalWaiters: [CheckedContinuation<Void, Never>] = []
    }

    private let state = Mutex(State())

    func wait() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let (passNow, arrived) = state.withLock { state -> (Bool, [CheckedContinuation<Void, Never>]) in
                state.arrivals += 1
                let arrived = state.arrivalWaiters
                state.arrivalWaiters = []
                if state.isOpen { return (true, arrived) }
                state.waiters.append(continuation)
                return (false, arrived)
            }
            for waiter in arrived {
                waiter.resume()
            }
            if passNow { continuation.resume() }
        }
    }

    /// 호출이 한 번이라도 `wait()`에 오면 돌아온다. 이미 왔으면 곧바로 돌아온다.
    /// 오지 않으면 끝나지 않으니, 부르는 테스트에 `.timeLimit`를 둔다.
    func arrival() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let arrivedAlready = state.withLock { state -> Bool in
                if state.arrivals > 0 { return true }
                state.arrivalWaiters.append(continuation)
                return false
            }
            if arrivedAlready { continuation.resume() }
        }
    }

    func open() {
        let waiters = state.withLock { state -> [CheckedContinuation<Void, Never>] in
            state.isOpen = true
            let waiters = state.waiters
            state.waiters = []
            return waiters
        }
        for waiter in waiters {
            waiter.resume()
        }
    }
}

/// `POST /sessions/{id}/photos`·`POST /photos/{id}/uploaded` 가짜.
///
/// - 등록: 그 키에 정한 에러가 있으면 그것, 아니면 넣은 결과를 차례로, 다 쓰면 성공(`UploadQueueFixtures.registration`).
/// - 완료 통보: 넣은 결과를 차례로, 다 쓰면 성공(202).
/// - `holdRegister(_:)`로 문을 걸면 등록 호출을 기록한 뒤 문이 열릴 때까지 붙잡는다.
final class FakePhotoUploadAPI: PhotoUploadAPI, Sendable {
    struct RegisterCall: Sendable, Equatable {
        let sessionId: String
        let idempotencyKey: String
        let request: PhotoRegisterRequest
    }

    private struct State {
        var registerScript: [Result<PhotoRegistration, APIError>] = []
        var registerFailures: [String: APIError] = [:]
        var uploadedScript: [Result<Void, APIError>] = []
        var registerCalls: [RegisterCall] = []
        var uploadedCalls: [String] = []
        var gate: UploadGate?
    }

    private let state = Mutex(State())

    /// 등록 호출, 받은 순서대로.
    var registerCalls: [RegisterCall] {
        state.withLock { $0.registerCalls }
    }

    /// 완료 통보가 받은 `photoId`, 받은 순서대로.
    var uploadedCalls: [String] {
        state.withLock { $0.uploadedCalls }
    }

    /// 등록 결과를 차례로 쓰도록 뒤에 더한다.
    func scriptRegister(_ results: Result<PhotoRegistration, APIError>...) {
        state.withLock { $0.registerScript.append(contentsOf: results) }
    }

    /// 그 키의 등록은 늘 이 에러. nil이면 지운다.
    func failRegister(key: String, with error: APIError?) {
        state.withLock { $0.registerFailures[key] = error }
    }

    /// 완료 통보 결과를 차례로 쓰도록 뒤에 더한다.
    func scriptUploaded(_ results: Result<Void, APIError>...) {
        state.withLock { $0.uploadedScript.append(contentsOf: results) }
    }

    /// 등록 호출을 이 문에 붙잡는다.
    func holdRegister(_ gate: UploadGate) {
        state.withLock { $0.gate = gate }
    }

    func registerPhoto(
        sessionId: String, idempotencyKey: String, request: PhotoRegisterRequest
    ) async throws -> PhotoRegistration {
        let call = RegisterCall(sessionId: sessionId, idempotencyKey: idempotencyKey, request: request)
        let (result, gate) = state.withLock { state -> (Result<PhotoRegistration, APIError>, UploadGate?) in
            state.registerCalls.append(call)
            let number = state.registerCalls.count
            if let failure = state.registerFailures[idempotencyKey] {
                return (.failure(failure), state.gate)
            }
            if !state.registerScript.isEmpty {
                return (state.registerScript.removeFirst(), state.gate)
            }
            return (.success(UploadQueueFixtures.registration(key: idempotencyKey, number: number)), state.gate)
        }
        if let gate {
            await gate.wait()
        }
        return try result.get()
    }

    func markUploaded(photoId: String) async throws {
        let result = state.withLock { state -> Result<Void, APIError> in
            state.uploadedCalls.append(photoId)
            return state.uploadedScript.isEmpty ? .success(()) : state.uploadedScript.removeFirst()
        }
        try result.get()
    }
}

/// 백그라운드 PUT 가짜. 시작하면 그 키가 "시스템에서 도는 중"이 되고, `finish(key:)`로 끝낸다.
final class FakeBackgroundUploader: BackgroundUploader, Sendable {
    struct Start: Sendable, Equatable {
        let file: URL
        let url: URL
        let headers: [String: String]
        let key: String
    }

    private struct State {
        var starts: [Start] = []
        var active: Set<String>
    }

    private let state: Mutex<State>

    /// `uploading`: 처음부터 시스템에서 돌고 있는 키(앱을 다시 연 경우).
    init(uploading: Set<String> = []) {
        self.state = Mutex(State(active: uploading))
    }

    /// 시작한 PUT, 시작한 순서대로.
    var starts: [Start] {
        state.withLock { $0.starts }
    }

    /// 그 키의 PUT을 시스템에서 끝낸다(성공·실패는 큐에 `uploadFinished`로 따로 알린다).
    func finish(key: String) {
        _ = state.withLock { $0.active.remove(key) }
    }

    func startUpload(file: URL, to url: URL, headers: [String: String], key: String) async {
        state.withLock { state in
            state.starts.append(Start(file: file, url: url, headers: headers, key: key))
            state.active.insert(key)
        }
    }

    func isUploading(key: String) async -> Bool {
        state.withLock { $0.active.contains(key) }
    }
}

/// 큐와 가짜를 한데 묶는다.
struct UploadQueueHarness {
    let directory: UploadQueueDirectory
    let api: FakePhotoUploadAPI
    let uploader: FakeBackgroundUploader
    let queue: UploadQueue

    init(
        directory: UploadQueueDirectory,
        api: FakePhotoUploadAPI = FakePhotoUploadAPI(),
        uploader: FakeBackgroundUploader = FakeBackgroundUploader()
    ) {
        self.directory = directory
        self.api = api
        self.uploader = uploader
        self.queue = UploadQueue(
            rootDirectory: directory.url,
            userId: UploadQueueFixtures.userId,
            api: api,
            uploader: uploader,
            now: { UploadQueueFixtures.now }
        )
    }

    /// 같은 폴더로 큐를 새로 만든다(앱 다시 열기). 가짜도 새것.
    func reopened(
        api: FakePhotoUploadAPI = FakePhotoUploadAPI(),
        uploader: FakeBackgroundUploader = FakeBackgroundUploader()
    ) -> UploadQueueHarness {
        UploadQueueHarness(directory: directory, api: api, uploader: uploader)
    }

    /// 그 키의 PUT을 끝내고 큐에 알린다.
    func finishUpload(key: String, succeeded: Bool) async {
        uploader.finish(key: key)
        await queue.uploadFinished(key: key, succeeded: succeeded)
    }

    /// 큐가 가진 그 키의 항목.
    func item(_ key: String) async -> PhotoMeta? {
        await queue.items().first { $0.key == key }
    }
}

enum UploadQueueFixtures {
    static let userId = "usr_A111"
    static let sessionId = "se_1"
    static let now = ISO8601DateFormatter().date(from: "2026-11-09T03:00:00Z")!
    static let expiresAt = ISO8601DateFormatter().date(from: "2026-11-09T03:15:00Z")!
    static let offline = APIError.network(.notConnectedToInternet)
    static let serverError = APIError.server(status: 500, code: "INTERNAL_ERROR", message: "잠시 뒤에 다시 해 주세요")
    static let uploadNotFound = APIError.server(
        status: 409, code: "UPLOAD_NOT_FOUND", message: "올라간 사진을 찾지 못했어요")

    /// 전처리한 JPEG 대신 쓰는 2,002바이트.
    static let jpeg: Data = Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 0x5A, count: 1_996) + Data([0xFF, 0xD9])

    /// 가짜 등록이 기본으로 주는 응답. 같은 키면 같은 `photoId`, 주소는 호출마다 다르다.
    static func registration(key: String, number: Int) -> PhotoRegistration {
        registration(photoId: "ph_\(key.prefix(8))", number: number)
    }

    static func registration(photoId: String, number: Int) -> PhotoRegistration {
        PhotoRegistration(
            photoId: photoId,
            uploadUrl: URL(string: "https://storage.example.test/photos/\(photoId).jpg?X-Amz-Signature=sig\(number)")!,
            uploadHeaders: ["Content-Type": "image/jpeg", "x-amz-meta-try": "\(number)"],
            expiresAt: expiresAt
        )
    }

    /// `meta.json`의 `state`만 바꿔 쓴다(앱이 그 상태에서 꺼진 것처럼). 다른 칸은 큐가 쓴 그대로 둔다.
    static func rewriteState(in photoDirectory: URL, to state: String) throws {
        let metaURL = photoDirectory.appendingPathComponent("meta.json")
        let data = try Data(contentsOf: metaURL)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        object["state"] = state
        try JSONSerialization.data(withJSONObject: object).write(to: metaURL)
    }

    /// `meta.json`의 `state` 글자.
    static func stateOnDisk(in photoDirectory: URL) -> String? {
        let metaURL = photoDirectory.appendingPathComponent("meta.json")
        guard let data = try? Data(contentsOf: metaURL),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return object["state"] as? String
    }
}

enum UploadQueueWaiting {
    /// `condition`이 참이 될 때까지 기다린다. 시간 안에 참이 되면 true.
    static func until(timeout: Duration = .seconds(2), _ condition: () -> Bool) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while !condition() {
            if clock.now >= deadline { return false }
            try? await Task.sleep(for: .milliseconds(5))
        }
        return true
    }
}
