import APIClient
import Foundation
import Testing

@Suite
struct ReviewSentencesAPITests {
    private static let baseURL = URL(string: "https://api.example.test/v1")!
    private static let tokens = Tokens(accessToken: "access-sentences-555", refreshToken: "refresh-sentences-555")

    private static func makeService(_ fake: ReviewFakeTransport) -> APIService {
        APIService(baseURL: baseURL, tokenStore: InMemoryTokenStore(tokens: tokens), transport: fake)
    }

    @Test(
        "REV-14 V53 sentences(photoId ph_1) → GET /photos/ph_1/sentences 1번, 문장을 idx 순으로 읽음(marked·recommended 꼬리표). 대조군: 부르지 않음 → 0번"
    )
    func sentencesReadsPageSentences() async throws {
        let body = """
            { "sentences": [
                { "idx": 1, "text": "첫 문장", "marked": false, "recommended": false },
                { "idx": 2, "text": "둘째 문장", "marked": false, "recommended": true },
                { "idx": 3, "text": "셋째 문장", "marked": true, "recommended": false },
                { "idx": 4, "text": "넷째 문장", "marked": true, "recommended": false }
            ] }
            """
        let fake = ReviewFakeTransport(replies: [.json(200, body)])
        let service = Self.makeService(fake)

        // 대조군: 부르기 전에는 요청 없음
        #expect(fake.callCount == 0)

        let sentences = try await service.sentences(photoId: "ph_1")

        #expect(fake.callCount == 1)
        let request = try #require(fake.requests.first)
        #expect(request.method == .get)
        #expect(request.path == "/photos/ph_1/sentences")
        #expect(request.header("Authorization") == "Bearer access-sentences-555")
        #expect(
            sentences == [
                ReviewSentence(idx: 1, text: "첫 문장", marked: false, recommended: false),
                ReviewSentence(idx: 2, text: "둘째 문장", marked: false, recommended: true),
                ReviewSentence(idx: 3, text: "셋째 문장", marked: true, recommended: false),
                ReviewSentence(idx: 4, text: "넷째 문장", marked: true, recommended: false),
            ])
    }

    @Test("REV-14 V53 sentences 연결 실패 → APIError.network / 404 → APIError.server(404)")
    func sentencesErrors() async throws {
        let fake = ReviewFakeTransport(replies: [
            .failure(URLError(.notConnectedToInternet)),
            .json(404, #"{ "code": "NOT_FOUND", "message": "찾을 수 없어요" }"#),
        ])
        let service = Self.makeService(fake)

        await #expect(throws: APIError.network(.notConnectedToInternet)) {
            _ = try await service.sentences(photoId: "ph_1")
        }
        await #expect(throws: APIError.server(status: 404, code: "NOT_FOUND", message: "찾을 수 없어요")) {
            _ = try await service.sentences(photoId: "ph_1")
        }
        #expect(fake.callCount == 2)
    }
}
