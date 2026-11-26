import APIClient

/// 네트워크·서버 실패 문구. 화면 고유의 에러 코드(409 `BOOK_DUPLICATE` 등)와 422 서버 `message`는 그 화면이 먼저 잡는다.
enum ErrorText {
    static var offline: String { String(localized: .errorOffline) }
    static var offlineShowingCache: String { String(localized: .errorOfflineShowingCache) }
    static var retryLater: String { String(localized: .errorRetryLater) }
    /// "다시 해 보기" 버튼. 모든 화면이 이 키 하나를 쓴다(SEO-171).
    static var retry: String { String(localized: .errorRetry) }

    /// 실패한 동작. "○○하지 못했어요. 다시 해 주세요"의 ○○.
    enum Action {
        case save
        case edit
        case add
        case confirm
    }

    static func failed(_ action: Action) -> String {
        switch action {
        case .save: String(localized: .errorFailedSave)
        case .edit: String(localized: .errorFailedEdit)
        case .add: String(localized: .errorFailedAdd)
        case .confirm: String(localized: .errorFailedConfirm)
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
