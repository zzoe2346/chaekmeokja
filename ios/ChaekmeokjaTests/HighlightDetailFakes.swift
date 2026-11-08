import APIClient
import Foundation
import Synchronization

@testable import Chaekmeokja

/// 문장 상세 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights/{id}`·`/similar` 가짜. 넣은 결과를 늘 돌려주고, 받은 `id`를 남긴다.
final class FakeHighlightDetailAPI: HighlightDetailAPI, Sendable {
    private struct State {
        var detailIDs: [String] = []
        var similarIDs: [String] = []
    }

    private let state = Mutex(State())
    private let detailResult: Result<HighlightDetail, APIError>
    private let similarResult: Result<[SimilarHighlight], APIError>

    init(
        detail: Result<HighlightDetail, APIError>,
        similar: Result<[SimilarHighlight], APIError> = .success([])
    ) {
        self.detailResult = detail
        self.similarResult = similar
    }

    /// `detail`이 받은 `id`, 받은 순서대로.
    var detailIDs: [String] {
        state.withLock { $0.detailIDs }
    }

    /// `similar`가 받은 `id`, 받은 순서대로.
    var similarIDs: [String] {
        state.withLock { $0.similarIDs }
    }

    func detail(id: String) async throws -> HighlightDetail {
        state.withLock { $0.detailIDs.append(id) }
        return try detailResult.get()
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        state.withLock { $0.similarIDs.append(id) }
        return try similarResult.get()
    }
}

/// 화면 모델이 넘긴 값을 남긴다(연관 문장 경로, 해보기 `id`).
@MainActor
final class DetailCallRecorder {
    var routes: [HighlightRoute] = []
    var actionIDs: [String] = []
}

enum HighlightDetailFixtures {
    static let notFound = APIError.server(status: 404, code: "NOT_FOUND", message: "문장을 찾을 수 없어요")
    static let serverError = MySentencesFixtures.serverError

    static let bookA = MySentencesFixtures.bookA

    /// 2026-10-24 00:30(Asia/Seoul). UTC로는 10월 23일이다.
    static let defaultSavedAt = MySentencesFixtures.date("2026-10-23T15:30:00Z")

    static func detail(
        id: String = "hl_1",
        text: String = "작은 습관이 큰 차이를 만든다",
        page: Int? = 132,
        savedAt: Date = defaultSavedAt,
        book: HighlightBookLabel? = bookA,
        photoId: String? = "ph_1",
        actions: [HighlightAction] = []
    ) -> HighlightDetail {
        HighlightDetail(
            id: id,
            text: text,
            page: page,
            savedAt: savedAt,
            book: book,
            photoId: photoId,
            actions: actions
        )
    }

    static func similar(_ id: String, bookId: String?, bookTitle: String?, page: Int?) -> SimilarHighlight {
        SimilarHighlight(id: id, text: "연관 문장 \(id)", bookId: bookId, bookTitle: bookTitle, page: page)
    }
}

/// 가짜를 넘긴 문장 상세 화면 모델 하나. 시계는 2026-11-08 10:00(Asia/Seoul)에 고정한다.
@MainActor
struct HighlightDetailHarness {
    let model: HighlightDetailModel
    let api: FakeHighlightDetailAPI

    init(
        id: String = "hl_1",
        api: FakeHighlightDetailAPI,
        openHighlight: @escaping @MainActor (HighlightRoute) -> Void = { _ in },
        onSelectAction: (@MainActor (String) -> Void)? = nil
    ) {
        self.api = api
        let now = MySentencesFixtures.now
        self.model = HighlightDetailModel(
            id: id,
            detailAPI: api,
            openHighlight: openHighlight,
            onSelectAction: onSelectAction,
            now: { now },
            timeZone: MySentencesFixtures.seoul
        )
    }
}
