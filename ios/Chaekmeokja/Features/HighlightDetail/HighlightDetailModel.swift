import APIClient
import Foundation
import Observation

/// 문장 상세로 가는 길. 문장 탭·서재·복습 카드의 `NavigationStack`이 쌓는다.
struct HighlightRoute: Hashable {
    let highlightId: String
}

/// 문장 상세(S13) 화면 모델. 모양은 `v2-HighlightDetail`, `v2-HighlightMenu` 보드.
@MainActor
@Observable
final class HighlightDetailModel {
    enum Phase: Equatable {
        case loading
        case loaded
        /// 상세가 404. 지운 문장이다.
        case deleted
        case failed
    }

    enum MenuItem: Equatable {
        case changePage
        case delete
    }

    struct ActionRow: Equatable, Identifiable {
        let id: String
        let content: String
        let isDone: Bool
    }

    struct SimilarRow: Equatable, Identifiable {
        let id: String
        let text: String
        /// "같은 책, 171쪽", "다른 책 제목, 48쪽", 쪽수가 없으면 앞쪽만.
        let source: String
    }

    let id: String
    private(set) var phase: Phase = .loading
    private(set) var detail: HighlightDetail?
    private var similarItems: [SimilarHighlight] = []
    private var hasAppeared = false

    private let detailAPI: any HighlightDetailAPI
    private let openHighlight: @MainActor (HighlightRoute) -> Void
    private let onSelectAction: (@MainActor (String) -> Void)?
    private let now: @Sendable () -> Date
    private let timeZone: TimeZone

    /// 연관 있는 문장은 앞에서 3개까지 보인다(spec MY-04).
    private static let similarLimit = 3

    /// - Parameters:
    ///   - openHighlight: 연관 있는 문장을 누를 때. 부르는 쪽 스택에 S13을 쌓는다.
    ///   - onSelectAction: 해보기 줄을 누를 때(해보기 `id`). nil이면 누를 수 없다.
    init(
        id: String,
        detailAPI: any HighlightDetailAPI,
        openHighlight: @escaping @MainActor (HighlightRoute) -> Void = { _ in },
        onSelectAction: (@MainActor (String) -> Void)? = nil,
        now: @escaping @Sendable () -> Date = { .now },
        timeZone: TimeZone = .current
    ) {
        self.id = id
        self.detailAPI = detailAPI
        self.openHighlight = openHighlight
        self.onSelectAction = onSelectAction
        self.now = now
        self.timeZone = timeZone
    }

    // MARK: 보이는 값

    var statusMessage: String? {
        switch phase {
        case .deleted: "지운 문장이에요"
        case .failed: "문장을 불러오지 못했어요"
        case .loading, .loaded: nil
        }
    }

    var bookTitle: String? { detail?.book?.title }

    /// "132쪽, 10월 24일에 먹음". 쪽수가 없으면 날짜만, 해가 다르면 연도를 붙인다.
    var dateLine: String? {
        guard let detail else { return nil }
        let date = "\(Self.dateText(detail.savedAt, now: now(), timeZone: timeZone))에 먹음"
        guard let page = detail.page else { return date }
        return "\(page)쪽, \(date)"
    }

    var hasPhoto: Bool { detail?.photoId != nil }

    var menuItems: [MenuItem] {
        hasPhoto ? [.changePage, .delete] : [.delete]
    }

    var actions: [ActionRow] {
        (detail?.actions ?? []).map { ActionRow(id: $0.id, content: $0.content, isDone: $0.isDone) }
    }

    var similar: [SimilarRow] {
        let bookId = detail?.book?.id
        return similarItems.prefix(Self.similarLimit).map { item in
            SimilarRow(id: item.id, text: item.text, source: Self.similarSource(item, currentBookId: bookId))
        }
    }

    var canSelectAction: Bool { onSelectAction != nil }

    static func similarSource(_ item: SimilarHighlight, currentBookId: String?) -> String {
        let book: String
        if let bookId = item.bookId, bookId == currentBookId {
            book = "같은 책"
        } else {
            book = item.bookTitle ?? "지운 책"
        }
        guard let page = item.page else { return book }
        return "\(book), \(page)쪽"
    }

    /// "10월 24일", 해가 다르면 "2025년 10월 24일". 사용자 기기 시간대로.
    static func dateText(_ date: Date, now: Date, timeZone: TimeZone) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        if parts.year == calendar.component(.year, from: now) {
            return "\(month)월 \(day)일"
        }
        return "\(parts.year ?? 0)년 \(month)월 \(day)일"
    }

    // MARK: 동작

    /// 들어올 때. 상세와 연관 있는 문장을 함께 부른다.
    func onAppear() async {
        guard !hasAppeared else { return }
        hasAppeared = true
        await load()
    }

    /// 불러오지 못함의 "다시 해 보기".
    func retry() async {
        await load()
    }

    func selectAction(id: String) {
        onSelectAction?(id)
    }

    func selectSimilar(id: String) {
        openHighlight(HighlightRoute(highlightId: id))
    }

    private func load() async {
        phase = .loading
        let detailAPI = detailAPI
        let id = id
        // 화면의 `.task`가 취소돼도 받던 것을 끝까지 받는다.
        let task = Task {
            async let detail = Result { try await detailAPI.detail(id: id) }
            async let similar = Result { try await detailAPI.similar(id: id) }
            return await (detail, similar)
        }
        let (detailResult, similarResult) = await task.value
        switch detailResult {
        case .success(let detail):
            self.detail = detail
            similarItems = (try? similarResult.get()) ?? []
            phase = .loaded
        case .failure(APIError.server(status: 404, _, _)):
            detail = nil
            similarItems = []
            phase = .deleted
        case .failure:
            detail = nil
            similarItems = []
            phase = .failed
        }
    }
}

extension Result where Failure == any Error {
    /// 비동기 던지는 호출을 `Result`로.
    init(catching body: () async throws -> Success) async {
        do {
            self = .success(try await body())
        } catch {
            self = .failure(error)
        }
    }
}

/// 문장 상세 API가 없는 자리(미리 보기, 다른 화면만 보는 테스트).
struct NoHighlightDetailAPI: HighlightDetailAPI {
    func detail(id: String) async throws -> HighlightDetail {
        throw APIError.unexpected(status: 0)
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        throw APIError.unexpected(status: 0)
    }
}
