import APIClient

/// 서버 `ErrorCode.java`의 에러 코드. `rawValue`가 서버가 보내는 글자 그대로다.
/// 화면 모델은 코드 글자 대신 이 값으로 분기한다(SEO-174).
enum ServerErrorCode: String, CaseIterable, Sendable {
    case badRequest = "BAD_REQUEST"
    case unauthorized = "UNAUTHORIZED"
    case refreshTokenInvalid = "REFRESH_TOKEN_INVALID"
    case providerTokenInvalid = "PROVIDER_TOKEN_INVALID"
    case forbidden = "FORBIDDEN"
    case notFound = "NOT_FOUND"
    case accountExists = "ACCOUNT_EXISTS"
    case bookDuplicate = "BOOK_DUPLICATE"
    case bookHasOpenSession = "BOOK_HAS_OPEN_SESSION"
    case sessionAlreadyOpen = "SESSION_ALREADY_OPEN"
    case sessionClosed = "SESSION_CLOSED"
    case photoLimitReached = "PHOTO_LIMIT_REACHED"
    case uploadNotFound = "UPLOAD_NOT_FOUND"
    case reviewNotReady = "REVIEW_NOT_READY"
    case noHighlights = "NO_HIGHLIGHTS"
    case regenerateLimit = "REGENERATE_LIMIT"
    case invalidState = "INVALID_STATE"
    case idempotencyInProgress = "IDEMPOTENCY_IN_PROGRESS"
    case suggestionInProgress = "SUGGESTION_IN_PROGRESS"
    case restoreExpired = "RESTORE_EXPIRED"
    case photoTooLarge = "PHOTO_TOO_LARGE"
    case invalidSelection = "INVALID_SELECTION"
    case validationFailed = "VALIDATION_FAILED"
    case idempotencyKeyReused = "IDEMPOTENCY_KEY_REUSED"
    case rateLimited = "RATE_LIMITED"
    case actionUnavailable = "ACTION_UNAVAILABLE"
    case aiCorrectionUnavailable = "AI_CORRECTION_UNAVAILABLE"
    /// 503 책 찾기를 쓸 수 없음. 책 추가는 결과 목록 없이 직접 입력으로 이어 간다.
    case bookSearchUnavailable = "BOOK_SEARCH_UNAVAILABLE"
    case `internal` = "INTERNAL"

    /// 서버 에러의 코드. 서버 에러가 아니거나 표에 없는 코드면 nil.
    init?(_ error: any Error) {
        guard case APIError.server(_, let code, _) = error else { return nil }
        self.init(rawValue: code)
    }
}

/// 네트워크·서버 실패 문구. 서버 `message`는 화면에 쓰지 않고, 에러 코드는 `entry(for:on:)` 표에서 문구를 읽는다(SEO-174).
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
        /// 되짚어 보기 마치기.
        case complete
        /// 상태 바꾸기(해보기 체크, 책 다 읽음, 설정 토글).
        case change
        /// 지우기(문장, 책, 해보기).
        case delete
    }

    static func failed(_ action: Action) -> String {
        switch action {
        case .save: String(localized: .errorFailedSave)
        case .edit: String(localized: .errorFailedEdit)
        case .add: String(localized: .errorFailedAdd)
        case .confirm: String(localized: .errorFailedConfirm)
        case .complete: String(localized: .errorFailedComplete)
        case .change: String(localized: .errorFailedChange)
        case .delete: String(localized: .errorFailedDelete)
        }
    }

    /// 같은 코드에 화면마다 다른 말이 필요할 때의 화면 칸.
    enum Screen: CaseIterable {
        case bookAdd
        case bookEdit
        case bookDelete
        case actionSuggest
        case actionRegenerate
    }

    /// 표의 한 칸. `common`은 공통 문구(`failed(action)`, 동작이 없으면 `retryLater`)로 보낸다.
    enum Entry: Equatable {
        case text(String)
        case common
    }

    /// 에러 코드 → 앱 문구 표. 서버 코드 28개가 모두 여기 적힌다.
    static func entry(for code: ServerErrorCode, on screen: Screen? = nil) -> Entry {
        switch code {
        case .validationFailed:
            .text(String(localized: .errorValidationFailed))
        case .bookDuplicate:
            switch screen {
            case .bookAdd: .text(String(localized: .libraryAddDuplicate))
            case .bookEdit: .text(String(localized: .bookDetailEditDuplicate))
            default: .common
            }
        case .bookHasOpenSession:
            screen == .bookDelete ? .text(String(localized: .bookDetailDeleteOpenSessionMessage)) : .common
        case .suggestionInProgress:
            switch screen {
            case .actionSuggest, .actionRegenerate: .text(String(localized: .actionSuggestInProgressBanner))
            default: .common
            }
        case .actionUnavailable:
            screen == .actionRegenerate ? .text(String(localized: .actionSuggestRegenerateUnavailableBanner)) : .common
        // 화면이 동작으로 답하거나(이동, 다시 받기, 로그인) 사용자에게 공통 문구로 충분한 코드.
        case .badRequest, .unauthorized, .refreshTokenInvalid, .providerTokenInvalid, .forbidden, .notFound,
            .accountExists, .sessionAlreadyOpen, .sessionClosed, .photoLimitReached, .uploadNotFound,
            .reviewNotReady, .noHighlights, .regenerateLimit, .invalidState, .idempotencyInProgress,
            .restoreExpired, .photoTooLarge, .invalidSelection, .idempotencyKeyReused, .rateLimited,
            .aiCorrectionUnavailable, .bookSearchUnavailable, .internal:
            .common
        }
    }

    /// `entry(for:on:)`의 문구. `common`이면 nil.
    static func text(for code: ServerErrorCode, on screen: Screen? = nil) -> String? {
        if case .text(let text) = entry(for: code, on: screen) { return text }
        return nil
    }

    /// 서버 에러의 표 문구. 표에 없는 코드는 `retryLater`. 서버 에러가 아니거나 표에서 `common`이면 nil이라
    /// 부르는 화면이 제 실패 문구를 쓴다.
    static func serverText(for error: any Error, on screen: Screen? = nil) -> String? {
        guard case APIError.server = error else { return nil }
        guard let code = ServerErrorCode(error) else { return retryLater }
        return text(for: code, on: screen)
    }

    /// 연결 실패면 `offline`. 서버 에러는 `serverText(for:on:)`.
    /// 그 밖은 `action`이 있으면 `failed(action)`, 없으면 `retryLater`.
    static func message(for error: any Error, failed action: Action? = nil, on screen: Screen? = nil) -> String {
        if case APIError.network = error {
            return offline
        }
        if let text = serverText(for: error, on: screen) {
            return text
        }
        return action.map(failed) ?? retryLater
    }
}
