import APIClient
import Foundation

/// `-screen drawer`: 서랍 묶음 둘(오늘 3장, 어제 1장).
struct ScreenDrawerAPI: DrawerAPI {
    static let items: [DrawerItem] = [
        DrawerItem(
            sessionId: "ses_drawer_1", capturedAt: Date().addingTimeInterval(-3600), photoCount: 3,
            photoIds: ["ph_1", "ph_2", "ph_3"]),
        DrawerItem(
            sessionId: "ses_drawer_2", capturedAt: Date().addingTimeInterval(-26 * 3600), photoCount: 1,
            photoIds: ["ph_4"]),
    ]

    func startDrawerSession() async throws -> ReadingSession { throw APIError.unexpected(status: 0) }
    func startScanSession(bookId: String) async throws -> ReadingSession { throw APIError.unexpected(status: 0) }
    func drawer() async throws -> DrawerList {
        DrawerList(items: Self.items, pageCount: Self.items.reduce(0) { $0 + $1.photoCount })
    }
    func setSessionBook(sessionId: String, bookId: String) async throws -> ReadingSession {
        ReadingSession(
            id: sessionId, bookId: bookId, status: .reviewing, startedAt: Date(), endedAt: Date(), photoCount: 1)
    }
}
