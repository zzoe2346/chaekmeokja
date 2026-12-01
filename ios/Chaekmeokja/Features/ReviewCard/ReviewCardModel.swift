import APIClient
import DesignSystem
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

    /// "이 문장에서 나온 해보기" 줄. 문장 상세와 같은 모양(`DSActionRow`).
    struct ActionRow: Equatable, Identifiable {
        let id: String
        let content: String
        let isDone: Bool
    }

    let highlightId: String
    let reviewId: String?
    let header = String(localized: .reviewCardHeader)
    /// 해보기 칸 제목. 문장 상세와 같은 키(SEO-233).
    let actionsTitle = String(localized: .highlightSectionActions)
    /// 받은 단계. 받은 뒤 다른 화면(책 지우기 등)이 이 문장을 지우면 `phase`가 `.deleted`가 된다.
    private var loadPhase: Phase = .loading
    var phase: Phase {
        loadPhase == .loaded && store.isHighlightDeleted(id: highlightId) ? .deleted : loadPhase
    }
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

    /// 연관 있는 문장은 첫 하나만. 다른 화면에서 고치거나 지웠으면 `DataStore`의 값을 따른다(다시 받지 않는다).
    var similar: SimilarRow? {
        similarItems.first { !store.isHighlightDeleted(id: $0.id) }.map {
            SimilarRow(
                id: $0.id, text: store.highlight(id: $0.id)?.text ?? $0.text,
                source: Self.source(title: $0.bookTitle, page: $0.page))
        }
    }

    /// 그때 남긴 감상(읽기 전용, SEO-233). 감상이 없거나 세 칸 다 비었으면 nil.
    var feelingSummary: FeelingSummary.Content? {
        guard let feeling = detail?.feeling else { return nil }
        let memo = feeling.memo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard feeling.rating != nil || !feeling.emotions.isEmpty || !memo.isEmpty else { return nil }
        let levels = FeelingCopy.levels
        let level = feeling.rating.flatMap { levels.indices.contains($0 - 1) ? levels[$0 - 1] : nil }
        return FeelingSummary.Content(
            levelName: level?.name,
            levelMeaning: level?.meaning,
            emotions: feeling.emotions.map(FeelingCopy.emotionTitle),
            memo: memo.isEmpty ? nil : memo
        )
    }

    /// 감상 칸 머리. 감상이 없으면 머리 없이 "감상 남기기"만 보인다.
    var feelingHeader: String? { feelingSummary == nil ? nil : String(localized: .reviewCardFeelingTitle) }

    var feelingButtonTitle: String {
        feelingSummary == nil ? String(localized: .reviewCardFeelingLeave) : String(localized: .reviewCardFeelingEdit)
    }

    /// 이 문장에서 나온 해보기. 다른 화면에서 고치면 `DataStore`의 값을 따른다.
    var actions: [ActionRow] {
        (detail?.actions ?? []).map { ActionRow(id: $0.id, content: $0.content, isDone: $0.isDone) }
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
        loadPhase = .loading
        let (detailResult, similarResult) = await fetch()
        switch detailResult {
        case .success:
            showsDetail = true
            similarItems = (try? similarResult.get()) ?? []
            loadPhase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            showsDetail = false
            similarItems = []
            loadPhase = .deleted
        case .failure:
            showsDetail = false
            similarItems = []
            loadPhase = .failed
        }
    }

    func retry() async {
        await load()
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

    /// 감상 칸 "고치기"·"감상 남기기". 감상은 문장 상세에서 고친다. 카드 안 스택에 S13.
    func editFeeling() {
        path.append(.highlight(highlightId))
    }

    /// 해보기 줄 누르기. 카드 안 스택에 S18.
    func selectAction(id: String) {
        path.append(.action(id))
    }

    /// 위 막대 닫기.
    func close() {
        onClose()
    }
}
