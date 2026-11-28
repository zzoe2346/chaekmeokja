import Foundation
import os

/// 백그라운드 `URLSession`으로 저장소에 PUT한다. 앱이 꺼져도 시스템이 이어 올리고, 끝나면 앱을 깨운다(CAP-04).
/// 끝 알림은 `onFinish`(사진 키, 성공)로 넘긴다. 받은 주소와 헤더는 로그에 남기지 않는다.
final class BackgroundURLSessionUploader: NSObject, BackgroundUploader, URLSessionTaskDelegate, @unchecked Sendable {
    static let identifier = "com.chaekmeokja.app.photo-upload"
    /// 같은 이름의 백그라운드 세션은 한 프로세스에 하나만 둔다.
    static let shared = BackgroundURLSessionUploader()

    private let state = OSAllocatedUnfairLock<State>(initialState: State())
    private var session: URLSession!

    private struct State {
        var onFinish: (@Sendable (String, Bool) async -> Void)?
        /// `onFinish`를 넣기 전에 끝난 PUT(시스템이 앱을 깨운 직후). 넣을 때 넘긴다.
        var unreported: [(key: String, succeeded: Bool)] = []
        /// `handleEventsForBackgroundURLSession`이 준 완료 처리. 모든 이벤트를 넘긴 뒤 부른다.
        var systemCompletion: (@Sendable () -> Void)?
        /// 시스템 이벤트를 다 받았는데 완료 처리가 아직 없음. 넣으면 바로 부른다.
        var eventsFinished = false
        /// 넘기는 중인 끝 알림. 다 넘긴 뒤 완료 처리를 부른다(그 전에 앱이 멈추지 않게).
        var deliveries: [Task<Void, Never>] = []
    }

    private override init() {
        super.init()
        let configuration = URLSessionConfiguration.background(withIdentifier: Self.identifier)
        configuration.sessionSendsLaunchEvents = true
        configuration.isDiscretionary = false
        session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
    }

    func setOnFinish(_ handler: @escaping @Sendable (String, Bool) async -> Void) {
        let unreported = state.withLock { state in
            state.onFinish = handler
            defer { state.unreported = [] }
            return state.unreported
        }
        Task {
            for event in unreported {
                await handler(event.key, event.succeeded)
            }
        }
    }

    func setSystemCompletion(_ handler: @escaping @Sendable () -> Void) {
        let finished = state.withLock { state in
            state.systemCompletion = handler
            return state.eventsFinished
        }
        if finished { finishSystemEvents() }
    }

    func startUpload(file: URL, to url: URL, headers: [String: String], key: String) async {
        var request = URLRequest(url: url)
        request.httpMethod = "PUT"
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        let task = session.uploadTask(with: request, fromFile: file)
        task.taskDescription = key
        task.resume()
    }

    func isUploading(key: String) async -> Bool {
        let tasks = await session.allTasks
        return tasks.contains { $0.taskDescription == key && ($0.state == .running || $0.state == .suspended) }
    }

    func cancelUpload(key: String) async {
        let tasks = await session.allTasks
        for task in tasks where task.taskDescription == key {
            task.cancel()
        }
    }

    // MARK: URLSessionTaskDelegate

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let key = task.taskDescription else { return }
        let status = (task.response as? HTTPURLResponse)?.statusCode ?? 0
        let succeeded = error == nil && (200..<300).contains(status)
        let onFinish = state.withLock { state in
            if state.onFinish == nil { state.unreported.append((key, succeeded)) }
            return state.onFinish
        }
        guard let onFinish else { return }
        let delivery = Task { await onFinish(key, succeeded) }
        state.withLock { $0.deliveries.append(delivery) }
    }

    func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
        state.withLock { $0.eventsFinished = true }
        finishSystemEvents()
    }

    /// 넘기는 중인 끝 알림을 기다린 뒤 시스템 완료 처리를 한 번 부른다.
    private func finishSystemEvents() {
        let (completion, deliveries) = state.withLock { state in
            guard let completion = state.systemCompletion, state.eventsFinished else {
                return (nil as (@Sendable () -> Void)?, [Task<Void, Never>]())
            }
            defer {
                state.systemCompletion = nil
                state.eventsFinished = false
                state.deliveries = []
            }
            return (completion, state.deliveries)
        }
        guard let completion else { return }
        Task { @MainActor in
            for delivery in deliveries {
                await delivery.value
            }
            completion()
        }
    }
}
