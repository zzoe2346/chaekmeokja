/// 약관 두 가지의 버전. `/app-config`의 지금 버전과 `GET /me`의 사용자가 확인한 버전에 같이 쓴다.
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

    public init(
        minSupportedVersion: String,
        agreements: Agreements,
        bookTitleMaxLength: Int,
        bookAuthorMaxLength: Int,
        highlightEditMaxLength: Int? = nil,
        actionContentMaxLength: Int? = nil
    ) {
        self.minSupportedVersion = minSupportedVersion
        self.agreements = agreements
        self.bookTitleMaxLength = bookTitleMaxLength
        self.bookAuthorMaxLength = bookAuthorMaxLength
        self.highlightEditMaxLength = highlightEditMaxLength
        self.actionContentMaxLength = actionContentMaxLength
    }
}

/// 앱 설정 받기.
public protocol AppConfigAPI: Sendable {
    /// - Throws: `APIError`
    func appConfig() async throws -> AppConfig
}

extension APIService: AppConfigAPI {
    public func appConfig() async throws -> AppConfig {
        let output: Operations.appConfigGet.Output
        do {
            output = try await client.appConfigGet()
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else { throw APIError.unexpected(status: 200) }
            return AppConfig(
                minSupportedVersion: body.minSupportedVersion,
                agreements: Agreements(
                    termsVersion: body.agreements.termsVersion,
                    privacyVersion: body.agreements.privacyVersion
                ),
                bookTitleMaxLength: Int(body.policies.bookTitleMaxLength),
                bookAuthorMaxLength: Int(body.policies.bookAuthorMaxLength),
                highlightEditMaxLength: Int(body.policies.highlightEditMaxLength),
                actionContentMaxLength: Int(body.policies.actionContentMaxLength)
            )
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
