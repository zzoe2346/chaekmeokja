import Foundation

/// 로그아웃 때 이 기기의 푸시를 끈다(SET-04).
public protocol DeviceUnregisterAPI: Sendable {
    /// `DELETE /me/devices/{deviceId}`(204).
    /// - Throws: `APIError`
    func unregisterDevice(id: String) async throws
}

extension APIService: DeviceUnregisterAPI {
    public func unregisterDevice(id: String) async throws {
        try await sendNoContent(
            method: .delete, path: "/me/devices/\(RawJSON.pathSegment(id))", body: nil, operationID: "deviceUnregister")
    }
}
