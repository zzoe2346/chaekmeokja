import APIClient

/// 네트워크·서버 실패 문구. 화면 고유의 에러 코드(409 `BOOK_DUPLICATE` 등)와 422 서버 `message`는 그 화면이 먼저 잡는다.
enum ErrorText {
    static let offline = "인터넷에 연결되어 있지 않아요"
    static let offlineShowingCache = "인터넷에 연결되어 있지 않아요. 마지막으로 불러온 내용을 보여 드려요"
    static let retryLater = "잠시 뒤에 다시 해 주세요"

    /// 실패한 동작. "○○하지 못했어요. 다시 해 주세요"의 ○○.
    enum Action {
        case save
        case edit
        case add
        case confirm
    }

    static func failed(_ action: Action) -> String {
        switch action {
        case .save: "저장하지 못했어요. 다시 해 주세요"
        case .edit: "고치지 못했어요. 다시 해 주세요"
        case .add: "추가하지 못했어요. 다시 해 주세요"
        case .confirm: "확인하지 못했어요. 다시 해 주세요"
        }
    }

    /// 연결 실패면 `offline`. 그 밖은 `action`이 있으면 `failed(action)`, 없으면 `retryLater`.
    static func message(for error: any Error, failed action: Action? = nil) -> String {
        if case APIError.network = error {
            return offline
        }
        return action.map(failed) ?? retryLater
    }
}
