/// 온보딩 예시 책(`POST /onboarding/sample-book`). 저작권이 끝난 윤동주 「하늘과 바람과 별과 시」 한 쪽을
/// 서버가 문장까지 미리 넣어 만든다. 같은 사용자는 몇 번 불러도 처음 만든 것을 받는다.
public struct SampleBook: Sendable, Equatable {
    public var bookId: String
    public var sessionId: String
    public var photoId: String

    public init(bookId: String, sessionId: String, photoId: String) {
        self.bookId = bookId
        self.sessionId = sessionId
        self.photoId = photoId
    }
}

public protocol OnboardingAPI: Sendable {
    /// - Throws: `APIError`
    func sampleBook() async throws -> SampleBook
}

extension APIService: OnboardingAPI {
    public func sampleBook() async throws -> SampleBook {
        let output: Operations.onboardingSampleBook.Output
        do {
            output = try await client.onboardingSampleBook()
        } catch {
            throw APIError.from(error)
        }
        switch output {
        case .ok(let ok):
            guard case .json(let body) = ok.body else {
                throw APIError.unexpected(status: 200)
            }
            return SampleBook(bookId: body.bookId, sessionId: body.sessionId, photoId: body.photoId)
        case .default(let statusCode, let response):
            guard case .json(let body) = response.body else {
                throw APIError.unexpected(status: statusCode)
            }
            throw APIError.from(statusCode: statusCode, body: body)
        }
    }
}
