/// 이용약관과 개인정보 처리방침의 버전(AUTH-04). `/app-config`의 지금 버전과 `GET /me`의 사용자가 확인한 버전에 같이 쓴다.
/// 기기에 저장한 옛 확인 기록에 `aiProcessingVersion` 키가 있어도 합성 `Codable`이 건너뛰어 읽는다.
public struct Agreements: Sendable, Equatable, Codable {
    public var termsVersion: String
    public var privacyVersion: String

    public init(termsVersion: String, privacyVersion: String) {
        self.termsVersion = termsVersion
        self.privacyVersion = privacyVersion
    }
}

/// `GET /app-config`에서 앱이 쓰는 값.
public struct AppConfig: Sendable, Equatable, Codable {
    public var minSupportedVersion: String
    public var agreements: Agreements
    public var bookTitleMaxLength: Int
    public var bookAuthorMaxLength: Int
    /// 문장 고치기 글자 수(Character) 상한. 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 422를 보인다.
    public var highlightEditMaxLength: Int?
    /// 해보기 문구 글자 수(Character) 상한. 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 422를 보인다.
    public var actionContentMaxLength: Int?
    /// 흐림 경고 기준(P-CAP-02). `blurScore`가 이 값 미만이면 흐림 카드를 띄운다. 옛 캐시에 없으면 nil이고, 그때는 경고하지 않는다.
    public var blurWarnBelow: Double?
    /// 세션당 사진 한도(P-CAP-04). 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 409를 보인다.
    public var maxPhotosPerSession: Int?
    /// 올라간 사진을 기기에 두는 날 수(P-CAP-06). 옛 캐시에 없으면 nil이고, 그때는 지우지 않는다.
    public var localPhotoCacheDays: Int?
    /// 올라간 사진을 기기에 두는 합계 MB(P-CAP-06). 옛 캐시에 없으면 nil이고, 그때는 지우지 않는다.
    public var localPhotoCacheMB: Int?
    /// 직접 입력 글자 수(Character) 상한(REV-10). 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 422를 보인다.
    public var manualTextMaxLength: Int?
    /// 사진 한 장의 직접 입력 개수 상한(REV-10). 옛 캐시에 없으면 nil.
    public var reviewManualTextsMax: Int?
    /// 복습 알림 시각 단위(분, SET-01). 옛 캐시에 없으면 nil이고, 그때는 분을 1분씩 고르고 서버 422를 보인다.
    public var reviewTimeStepMinutes: Int?
    /// 계정 삭제 "기타 사유" 글자 수(Character) 상한(SET-05). 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 422를 보인다.
    public var deletionReasonMaxLength: Int?
    /// 한 독서에서 다시 제안받을 수 있는 횟수(P-ACT-02). 옛 캐시에 없으면 nil이고, 그때는 다 쓴 안내에 숫자를 빼고 보인다.
    public var maxRegenerations: Int?
    /// 기기 OCR 결과 JSON 바이트 상한(CAP-08). 옛 캐시에 없으면 nil이고, 그때는 `clientOcr`를 보내지 않는다. 아래 셋도 같다.
    public var photoClientOcrMaxBytes: Int?
    /// 기기 OCR 결과의 줄 수 상한.
    public var photoClientOcrMaxLines: Int?
    /// 기기 OCR 결과 한 줄의 단어 수 상한.
    public var photoClientOcrMaxWordsPerLine: Int?
    /// 기기 OCR 결과 한 줄의 글자 수(유니코드 코드 포인트) 상한.
    public var photoClientOcrMaxLineChars: Int?
    /// 한 줄 감상 길이(유니코드 코드 포인트) 상한(SEO-214). 옛 캐시에 없으면 nil이고, 그때는 앱이 막지 않고 서버 422를 보인다.
    public var feelingMemoMaxLength: Int?
    /// 돌림표를 보이기 전 기다림(ms, SEO-217). 옛 서버·옛 캐시에 없으면 nil이고, 그때는 기다리지 않고 곧바로 보인다.
    public var loadingIndicatorDelayMs: Int?
    /// 책 추가에서 책 검색을 쓰는지. 서버에 검색 키가 있을 때만 true. 옛 서버·옛 캐시에 없으면 nil이고, 그때는 쓰지 않는다.
    public var bookSearchEnabled: Bool?

    /// `loadingIndicatorDelayMs`를 `Duration`으로. 없으면 nil.
    public var loadingIndicatorDelay: Duration? { loadingIndicatorDelayMs.map { .milliseconds($0) } }

    public init(
        minSupportedVersion: String,
        agreements: Agreements,
        bookTitleMaxLength: Int,
        bookAuthorMaxLength: Int,
        highlightEditMaxLength: Int? = nil,
        actionContentMaxLength: Int? = nil,
        blurWarnBelow: Double? = nil,
        maxPhotosPerSession: Int? = nil,
        localPhotoCacheDays: Int? = nil,
        localPhotoCacheMB: Int? = nil,
        manualTextMaxLength: Int? = nil,
        reviewManualTextsMax: Int? = nil,
        reviewTimeStepMinutes: Int? = nil,
        deletionReasonMaxLength: Int? = nil,
        maxRegenerations: Int? = nil,
        photoClientOcrMaxBytes: Int? = nil,
        photoClientOcrMaxLines: Int? = nil,
        photoClientOcrMaxWordsPerLine: Int? = nil,
        photoClientOcrMaxLineChars: Int? = nil,
        feelingMemoMaxLength: Int? = nil,
        loadingIndicatorDelayMs: Int? = nil,
        bookSearchEnabled: Bool? = nil
    ) {
        self.bookSearchEnabled = bookSearchEnabled
        self.feelingMemoMaxLength = feelingMemoMaxLength
        self.loadingIndicatorDelayMs = loadingIndicatorDelayMs
        self.maxRegenerations = maxRegenerations
        self.photoClientOcrMaxBytes = photoClientOcrMaxBytes
        self.photoClientOcrMaxLines = photoClientOcrMaxLines
        self.photoClientOcrMaxWordsPerLine = photoClientOcrMaxWordsPerLine
        self.photoClientOcrMaxLineChars = photoClientOcrMaxLineChars
        self.reviewTimeStepMinutes = reviewTimeStepMinutes
        self.deletionReasonMaxLength = deletionReasonMaxLength
        self.minSupportedVersion = minSupportedVersion
        self.agreements = agreements
        self.bookTitleMaxLength = bookTitleMaxLength
        self.bookAuthorMaxLength = bookAuthorMaxLength
        self.highlightEditMaxLength = highlightEditMaxLength
        self.actionContentMaxLength = actionContentMaxLength
        self.blurWarnBelow = blurWarnBelow
        self.maxPhotosPerSession = maxPhotosPerSession
        self.localPhotoCacheDays = localPhotoCacheDays
        self.localPhotoCacheMB = localPhotoCacheMB
        self.manualTextMaxLength = manualTextMaxLength
        self.reviewManualTextsMax = reviewManualTextsMax
    }
}

/// 앱 설정 받기.
public protocol AppConfigAPI: Sendable {
    /// - Throws: `APIError`
    func appConfig() async throws -> AppConfig
}

extension APIService: AppConfigAPI {
    public func appConfig() async throws -> AppConfig {
        // 생성 타입은 정책 칸이 모두 필수라, 칸을 더한 서버와 옛 서버를 함께 읽으려고 원시 JSON으로 읽는다.
        // 앱이 쓰지 않는 칸이 빠져도 실패하지 않고, 새 칸이 없으면 nil이다.
        let body = try await getJSON(AppConfigBody.self, path: "/app-config", operationID: "appConfigGet")
        let policies = body.policies
        return AppConfig(
            minSupportedVersion: body.minSupportedVersion,
            agreements: body.agreements,
            bookTitleMaxLength: policies.bookTitleMaxLength,
            bookAuthorMaxLength: policies.bookAuthorMaxLength,
            highlightEditMaxLength: policies.highlightEditMaxLength,
            actionContentMaxLength: policies.actionContentMaxLength,
            blurWarnBelow: policies.blurWarnBelow,
            maxPhotosPerSession: policies.maxPhotosPerSession,
            localPhotoCacheDays: policies.localPhotoCacheDays,
            localPhotoCacheMB: policies.localPhotoCacheMB,
            manualTextMaxLength: policies.manualTextMaxLength,
            reviewManualTextsMax: policies.reviewManualTextsMax,
            reviewTimeStepMinutes: policies.reviewTimeStepMinutes,
            deletionReasonMaxLength: policies.deletionReasonMaxLength,
            maxRegenerations: policies.maxRegenerations,
            photoClientOcrMaxBytes: policies.photoClientOcrMaxBytes,
            photoClientOcrMaxLines: policies.photoClientOcrMaxLines,
            photoClientOcrMaxWordsPerLine: policies.photoClientOcrMaxWordsPerLine,
            photoClientOcrMaxLineChars: policies.photoClientOcrMaxLineChars,
            feelingMemoMaxLength: policies.feelingMemoMaxLength,
            loadingIndicatorDelayMs: policies.loadingIndicatorDelayMs,
            bookSearchEnabled: body.bookSearchEnabled
        )
    }
}

/// `GET /app-config` 본문 중 앱이 읽는 칸.
private struct AppConfigBody: Decodable, Sendable {
    struct Policies: Decodable, Sendable {
        var bookTitleMaxLength: Int
        var bookAuthorMaxLength: Int
        var highlightEditMaxLength: Int?
        var actionContentMaxLength: Int?
        var blurWarnBelow: Double?
        var maxPhotosPerSession: Int?
        var localPhotoCacheDays: Int?
        var localPhotoCacheMB: Int?
        var manualTextMaxLength: Int?
        var reviewManualTextsMax: Int?
        var reviewTimeStepMinutes: Int?
        var deletionReasonMaxLength: Int?
        var maxRegenerations: Int?
        var photoClientOcrMaxBytes: Int?
        var photoClientOcrMaxLines: Int?
        var photoClientOcrMaxWordsPerLine: Int?
        var photoClientOcrMaxLineChars: Int?
        var feelingMemoMaxLength: Int?
        var loadingIndicatorDelayMs: Int?
    }

    var minSupportedVersion: String
    var agreements: Agreements
    var policies: Policies
    var bookSearchEnabled: Bool?
}
