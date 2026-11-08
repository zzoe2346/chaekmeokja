import APIClient
import Foundation

/// 마지막 `GET /library` 응답을 사용자별 파일로 둔다. 문장 본문이 들어 있다.
///
/// 파일 보호 `completeUntilFirstUserAuthentication`. 로그아웃과 `AuthEvent.loggedOut`에 지운다(spec Decisions).
struct LibraryCache: Sendable {
    let directory: URL

    init(directory: URL) {
        self.directory = directory
    }

    /// 앱 기본 자리: Application Support/LibraryCache.
    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.init(directory: base.appendingPathComponent("LibraryCache", isDirectory: true))
    }

    func fileURL(userID: String) -> URL {
        let safe = String(userID.unicodeScalars.map { Self.allowed.contains($0) ? Character($0) : "_" })
        return directory.appendingPathComponent("library-\(safe).json", isDirectory: false)
    }

    func save(_ library: Library, userID: String) {
        guard let data = try? JSONEncoder().encode(library) else { return }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // 문장 본문이라 기기 백업에 넣지 않는다.
        var folder = directory
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? folder.setResourceValues(values)
        try? data.write(
            to: fileURL(userID: userID),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    func load(userID: String) -> Library? {
        guard let data = try? Data(contentsOf: fileURL(userID: userID)) else { return nil }
        return try? JSONDecoder().decode(Library.self, from: data)
    }

    /// 모든 사용자의 캐시를 지운다.
    func clear() {
        try? FileManager.default.removeItem(at: directory)
    }

    private static let allowed = CharacterSet(
        charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-_")
}
