import Foundation
import Network
import Synchronization

/// 연결이 끊겼다가 돌아올 때마다 하나씩 낸다(`NWPathMonitor`). 업로드 큐를 다시 돌리는 데 쓴다.
enum ConnectivityWatcher {
    static func restorations() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let monitor = NWPathMonitor()
            let wasOffline = Mutex(false)
            monitor.pathUpdateHandler = { path in
                let restored = wasOffline.withLock { wasOffline in
                    defer { wasOffline = path.status != .satisfied }
                    return wasOffline && path.status == .satisfied
                }
                if restored { continuation.yield() }
            }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "com.chaekmeokja.app.connectivity"))
        }
    }
}
