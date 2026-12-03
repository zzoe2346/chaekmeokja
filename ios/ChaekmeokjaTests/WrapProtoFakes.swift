import APIClient
import Foundation
import Observation

@testable import Chaekmeokja

/// 결산 장을 시제품대로(WRAP-PROTO) 테스트가 쓰는 가짜와 도우미.

/// 이 책의 문장 하나. 쪽수와 감정까지 정한다.
struct WrapProtoSentence {
    let id: String
    let text: String
    let savedAt: String
    let rating: Int?
    let page: Int?
    let emotions: [FeelingEmotion]
}

enum WrapProtoFixtures {
    static func highlight(_ sentence: WrapProtoSentence) -> Highlight {
        Highlight(
            id: sentence.id, text: sentence.text, page: sentence.page,
            savedAt: SummaryFeelingFixtures.date(sentence.savedAt), book: SummaryFeelingFixtures.book)
    }

    static func detail(_ sentence: WrapProtoSentence) -> HighlightDetail {
        FeelingFixtures.detail(
            HighlightDetailFixtures.detail(id: sentence.id, text: sentence.text, page: sentence.page),
            feeling: sentence.rating.map {
                FeelingFixtures.feeling(rating: $0, emotions: sentence.emotions, memo: "")
            })
    }
}

/// 쪽수·감정이 붙은 문장으로 `SummaryModel` 하나를 띄운다.
@MainActor
struct WrapProtoHarness {
    let model: SummaryModel
    let closes: ActionCloseRecorder

    /// `sentences`는 저장 순서(오래된 것 먼저). 이 책 문장 목록은 서버처럼 최신순 한 쪽으로 준다.
    init(summary: SessionSummary, sentences: [WrapProtoSentence]) {
        let log = SummaryCallLog()
        let closes = ActionCloseRecorder()
        let newestFirst = sentences.reversed().map(WrapProtoFixtures.highlight)
        let store = DataStore(
            highlightsAPI: SummaryFeelingFakeHighlightsAPI(
                log: log, first: .success(SummaryFeelingFixtures.page(newestFirst))),
            highlightDetailAPI: SummaryWrapFakeDetailAPI(sentences.map(WrapProtoFixtures.detail)),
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
    static func appeared(summary: SessionSummary, sentences: [WrapProtoSentence]) async -> WrapProtoHarness {
        let harness = WrapProtoHarness(summary: summary, sentences: sentences)
        await harness.model.onAppear()
        return harness
    }
}

/// `wrapHapticEvent`가 바뀔 때마다 새 값을 남긴다. 바뀜 알림 뒤 메인 액터에서 읽고 다시 지켜본다.
@MainActor
final class WrapHapticRecorder {
    private(set) var events: [SummaryModel.WrapHapticEvent] = []
    private let model: SummaryModel

    init(_ model: SummaryModel) {
        self.model = model
        observe()
    }

    private func observe() {
        withObservationTracking {
            _ = model.wrapHapticEvent
        } onChange: { [weak self] in
            Task { @MainActor in self?.record() }
        }
    }

    private func record() {
        if let event = model.wrapHapticEvent, events.last != event {
            events.append(event)
        }
        observe()
    }
}
