import APIClient
import Foundation

// 해보기 API가 없는 자리. `DataStore`의 기본값과 미리 보기, 다른 화면만 보는 테스트가 쓴다.

/// 해보기 API가 없는 자리(미리 보기, 시작 분기만 보는 테스트).
struct NoActionsAPI: ActionsAPI {
    func actionDetail(id: String) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }

    func list(status: ActionStatus, bookId: String?, cursor: String?, limit: Int) async throws -> ActionPage {
        throw APIError.unexpected(status: 0)
    }

    func update(id: String, content: String?, status: ActionStatus?) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }

    func deleteAction(id: String) async throws {
        throw APIError.unexpected(status: 0)
    }

    func restoreAction(id: String) async throws -> Action {
        throw APIError.unexpected(status: 0)
    }
}
