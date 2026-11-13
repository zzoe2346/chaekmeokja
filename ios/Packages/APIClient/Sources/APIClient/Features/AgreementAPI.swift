/// 나이 확인과 약관 확인.
public protocol AgreementAPI: Sendable {
    /// `POST /me/agreements`. 본문 `{ ageConfirmed: true, termsVersion, privacyVersion, aiProcessingVersion }`.
    ///
    /// - Throws: `APIError`. 버전이 지금 버전과 다르면 `.server(status: 422, …)`
    func confirmAgreements(_ agreements: Agreements) async throws
}

extension APIService: AgreementAPI {
    public func confirmAgreements(_ agreements: Agreements) async throws {
        let output: Operations.agreementConfirm.Output
        do {
            output = try await client.agreementConfirm(
                body: .json(
                    .init(
                        ageConfirmed: true,
                        aiProcessingVersion: agreements.aiProcessingVersion,
                        privacyVersion: agreements.privacyVersion,
                        termsVersion: agreements.termsVersion
                    ))
            )
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok:
            return
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else { throw APIError.unexpected(status: statusCode) }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
