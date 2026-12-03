import APIClient
import Foundation

@testable import Chaekmeokja

/// 독서 끝 결산 장(SEO-278) 테스트가 쓰는 가짜와 도우미.

/// `GET /highlights/{id}` 가짜. 정한 상세를 돌려주고, 모르는 id는 404. 비슷한 문장은 없다.
final class SummaryWrapFakeDetailAPI: HighlightDetailAPI, Sendable {
    private let details: [String: HighlightDetail]

    init(_ details: [HighlightDetail]) {
        var byID: [String: HighlightDetail] = [:]
        for detail in details {
            byID[detail.id] = detail
        }
        self.details = byID
    }

    func detail(id: String) async throws -> HighlightDetail {
        guard let detail = details[id] else { throw FeelingFixtures.notFound }
        return detail
    }

    func similar(id: String) async throws -> [SimilarHighlight] {
        []
    }
}

/// 이 책의 문장 하나와 그 울림(없으면 nil).
struct SummaryWrapSentence {
    let id: String
    let text: String
    let savedAt: String
    let rating: Int?
}

enum SummaryWrapFixtures {
    /// 지난 독서에서 남긴 문장. 울림 5라도 이번 독서에 들지 않는다.
    static let older = SummaryWrapSentence(
        id: "hl_old", text: "지난 독서의 인생문장", savedAt: "2026-11-20T01:00:00Z", rating: 5)

    /// 이번 독서에서 남긴 문장 5개, 저장 순서. 울림 3, 5, 없음, 5, 1.
    static let thisSession: [SummaryWrapSentence] = [
        SummaryWrapSentence(id: "hl_a", text: "첫 문장은 울림 3", savedAt: "2026-11-27T10:10:00Z", rating: 3),
        SummaryWrapSentence(id: "hl_b", text: "먼저 남긴 울림 5", savedAt: "2026-11-27T10:20:00Z", rating: 5),
        SummaryWrapSentence(id: "hl_c", text: "울림을 고르지 않은 문장", savedAt: "2026-11-27T10:30:00Z", rating: nil),
        SummaryWrapSentence(id: "hl_d", text: "나중에 남긴 울림 5", savedAt: "2026-11-27T10:40:00Z", rating: 5),
        SummaryWrapSentence(id: "hl_e", text: "마지막 문장은 울림 1", savedAt: "2026-11-27T10:50:00Z", rating: 1),
    ]

    static func highlight(_ sentence: SummaryWrapSentence) -> Highlight {
        Highlight(
            id: sentence.id, text: sentence.text, page: nil, savedAt: SummaryFeelingFixtures.date(sentence.savedAt),
            book: SummaryFeelingFixtures.book)
    }

    static func detail(_ sentence: SummaryWrapSentence) -> HighlightDetail {
        FeelingFixtures.detail(
            id: sentence.id, text: sentence.text,
            feeling: sentence.rating.map { FeelingFixtures.feeling(rating: $0, emotions: [], memo: "") })
    }

    static func summary(
        readSeconds: Int = 3480, savedCount: Int, actions: [SessionSummaryAction] = [],
        askNotification: Bool = false
    ) -> SessionSummary {
        SummaryFixtures.summary(
            readSeconds: readSeconds, savedCount: savedCount, actions: actions, askNotification: askNotification)
    }

    static var twoActions: [SessionSummaryAction] {
        [SummaryFixtures.savedAction(1), SummaryFixtures.savedAction(2)]
    }
}

/// 울림이 붙은 문장으로 `SummaryModel` 하나를 띄운다. 닫기는 `closes`에 남는다.
@MainActor
struct SummaryWrapHarness {
    let model: SummaryModel
    let closes: ActionCloseRecorder

    /// `sentences`는 저장 순서(오래된 것 먼저). 이 책 문장 목록은 서버처럼 최신순 한 쪽으로 준다.
    init(summary: SessionSummary, sentences: [SummaryWrapSentence]) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let newestFirst = sentences.reversed().map(SummaryWrapFixtures.highlight)
        let detailAPI = SummaryWrapFakeDetailAPI(sentences.map(SummaryWrapFixtures.detail))
        let store = DataStore(
            highlightsAPI: SummaryFeelingFakeHighlightsAPI(
                log: log, first: .success(SummaryFeelingFixtures.page(newestFirst))),
            highlightDetailAPI: detailAPI,
            bookDetailAPI: SummaryFakeBookDetailAPI(log: log, [.success(SummaryFixtures.book())])
        )
        self.closes = closes
        self.model = SummaryModel(
            sessionId: SummaryFixtures.sessionId,
            summaryAPI: SummaryFakeSummaryAPI(log: log, [.success(summary)]),
            sessionAPI: SummaryFakeSessionAPI(log: log, [.success(SummaryFixtures.session())]),
            store: store,
            onClose: { notice in closes.record(notice) },
            meAPI: SummaryNotifyFakeMeAPI(log: log, [.success(SummaryNotifyFixtures.me(reviewEnabled: false))]),
            settingsAPI: SummaryNotifyFakeSettingsAPI(log: log, [.success(SummaryNotifyFixtures.settings())]),
            notificationAuthorizer: SettingsPermissionFakeAuthorizer(status: .notDetermined),
            config: { SummaryFeelingFixtures.config(feelingMemoMaxLength: 500) }
        )
    }

    /// 화면을 띄우고 `onAppear()`가 끝나기를 기다린다.
    static func appeared(summary: SessionSummary, sentences: [SummaryWrapSentence]) async -> SummaryWrapHarness {
        let harness = SummaryWrapHarness(summary: summary, sentences: sentences)
        await harness.model.onAppear()
        return harness
    }
}
