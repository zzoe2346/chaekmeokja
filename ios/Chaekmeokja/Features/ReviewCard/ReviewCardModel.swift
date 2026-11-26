import APIClient
import Foundation
import Observation

/// 복습 카드로 가는 길. 푸시와 서재가 만든다.
struct ReviewCardRoute: Equatable, Sendable {
    let highlightId: String
    let reviewId: String?

    init(highlightId: String, reviewId: String?) {
        self.highlightId = highlightId
        self.reviewId = reviewId
    }

    /// 푸시 `userInfo`. `highlightId`가 `hl_` 문자열일 때만 만든다. `reviewId`는 `rv_` 문자열이면 담는다. (위험: 권한)
    init?(userInfo: [AnyHashable: Any]) {
        guard let highlightId = userInfo["highlightId"] as? String, highlightId.hasPrefix("hl_") else { return nil }
        self.highlightId = highlightId
        if let reviewId = userInfo["reviewId"] as? String, reviewId.hasPrefix("rv_") {
            self.reviewId = reviewId
        } else {
            self.reviewId = nil
        }
    }
}

/// 복습 카드(S16) 화면 모델. 모양은 `v2-ReviewCard` 보드.
@MainActor
@Observable
final class ReviewCardModel: Identifiable {
    enum Phase: Equatable {
        case loading
        case loaded
        case deleted
        case failed
    }

    struct SimilarRow: Equatable, Identifiable {
        let id: String
        let text: String
        /// "책 제목, 48쪽". 쪽수가 없으면 책 제목만.
        let source: String
    }

    let highlightId: String
    let reviewId: String?
    let header = String(localized: .reviewCardHeader)
    private(set) var phase: Phase = .loading
    /// 카드 문장. `DataStore`에서 읽어, 카드 안 S13에서 고치면 바로 바뀐다. 불러오지 못함·지움이면 nil.
    var detail: HighlightDetail? { showsDetail ? store.highlightDetail(id: highlightId) : nil }
    /// 마지막 불러오기가 실패했으면 false.
    private var showsDetail = false
    private var similarItems: [SimilarHighlight] = []
    /// 카드 안 스택. 연관 있는 문장이 S13을 쌓는다.
    var path: [HighlightRoute] = []

    private let store: DataStore
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone
    private let onClose: @MainActor () -> Void
    private var isLoading = false

    /// 같은 문장을 다시 열어도 새 카드로 보이게 인스턴스로 가린다.
    nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

    init(
        highlightId: String,
        reviewId: String?,
        store: DataStore,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current,
        onClose: @escaping @MainActor () -> Void = {}
    ) {
        self.highlightId = highlightId
        self.reviewId = reviewId
        self.store = store
        self.now = now
        self.timeZone = timeZone
        self.onClose = onClose
    }

    /// 문장을 큰따옴표로 감싼다.
    var quotedText: String? {
        detail.map { "\u{201C}\($0.text)\u{201D}" }
    }

    /// 출처 줄 "책 제목, 132쪽". 쪽수가 없으면 제목만.
    var sourceLine: String? {
        guard let detail else { return nil }
        return Self.source(title: detail.book?.title, page: detail.page)
    }

    /// 출처 줄 오른쪽 날짜 "오늘", "어제", "3일 전", "11월 1일". 이름은 머지된 테스트가 읽어 그대로 둔다.
    var eatenLine: String? {
        guard let detail else { return nil }
        return RelativeDay.text(for: detail.savedAt, now: now(), timeZone: timeZone)
    }

    private static func source(title: String?, page: Int?) -> String {
        let title = title ?? String(localized: .reviewCardDeletedBook)
        guard let page else { return title }
        return String(localized: .reviewCardSource(title, String(page)))
    }

    /// 연관 있는 문장은 첫 하나만.
    var similar: SimilarRow? {
        similarItems.first.map {
            SimilarRow(id: $0.id, text: $0.text, source: Self.source(title: $0.bookTitle, page: $0.page))
        }
    }

    var statusMessage: String? {
        switch phase {
        case .deleted: String(localized: .reviewCardDeleted)
        case .failed: String(localized: .reviewCardLoadFailed)
        case .loading, .loaded: nil
        }
    }

    /// 상세와 연관 있는 문장을 함께 부른다. 서재 값을 미리 그리지 않는다.
    func load() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        phase = .loading
        let (detailResult, similarResult) = await fetch()
        switch detailResult {
        case .success:
            showsDetail = true
            similarItems = (try? similarResult.get()) ?? []
            phase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            showsDetail = false
            similarItems = []
            phase = .deleted
        case .failure:
            showsDetail = false
            similarItems = []
            phase = .failed
        }
    }

    func retry() async {
        await load()
    }

    /// 카드 안 스택의 S13이나 다른 탭에서 문장, 책을 바꿨다(`AppModel.publish`). 카드 문장과 연관 있는 문장이
    /// 바뀌었거나 지워졌을 수 있어 조용히 다시 받는다. 받는 동안과 연결 실패에는 지금 내용을 둔다.
    func dataDidChange() async {
        guard !isLoading, phase == .loaded else { return }
        isLoading = true
        defer { isLoading = false }
        let (detailResult, similarResult) = await fetch()
        switch detailResult {
        case .success:
            showsDetail = true
            similarItems = (try? similarResult.get()) ?? []
        case .failure(APIError.server(status: 404, _, _)):
            showsDetail = false
            similarItems = []
            phase = .deleted
        case .failure:
            break
        }
    }

    /// 상세와 연관 있는 문장을 함께 받는다. 상세는 `DataStore`에 넣는다.
    /// 화면의 `.task`가 취소돼도 받던 것을 끝까지 받는다(`DataStore`가 요청을 제 Task에서 돌린다).
    private func fetch() async -> (Result<HighlightDetail, any Error>, Result<[SimilarHighlight], any Error>) {
        let store = store
        let id = highlightId
        async let detail = Result { try await store.loadHighlight(id: id) }
        async let similar = Result { try await store.loadSimilarHighlights(id: id) }
        return await (detail, similar)
    }

    /// 연관 있는 문장 누르기. 카드 안 스택에 S13.
    func selectSimilar() {
        guard let similar else { return }
        path.append(HighlightRoute(highlightId: similar.id))
    }

    /// "확인"과 닫기.
    func close() {
        onClose()
    }
}
