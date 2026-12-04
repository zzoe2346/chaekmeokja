import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 개발 도구와 카탈로그가 가짜 데이터로 여는 결산 화면(SEO-285, `-screen summary -state wrap`).
/// 실제 화면처럼 `appModel`의 의존성으로 화면 모델을 만든다.
@MainActor
@Suite
struct FlowCompareTests {
    // MARK: - V3 가짜 데이터 결산

    @Test(
        "SEO-285 V3 -screen summary -state wrap → 결산 칸 4개(time, levels, life, actions), 인생문장(울림 5), 문장 2개 이상 중 울림 있는 문장 2개 이상·5단계 1개 이상, 해보기 2개"
    )
    func wrapStateShowsAllPages() async throws {
        let launch = ScreenLaunch(.summary, state: .wrap)
        await launch.open()
        #expect(launch.appModel.presentedSession == .summary(sessionId: ScreenLaunch.sessionId))
        let model = Self.summaryModel(launch)

        await model.onAppear()

        #expect(model.wrapPages == [.time, .levels, .life, .actions])
        #expect(model.isLifeLevel == true)
        #expect(model.feelingItems.count >= 2)

        var ratings: [Int] = []
        for item in model.feelingItems {
            let detail = try await launch.appModel.highlightDetailAPI.detail(id: item.id)
            if let rating = detail.feeling?.rating { ratings.append(rating) }
        }
        #expect(ratings.count >= 2, "울림: \(ratings)")
        #expect(ratings.contains(5), "울림: \(ratings)")

        let summary = try await launch.appModel.sessionSummaryAPI.summary(sessionId: ScreenLaunch.sessionId)
        #expect(summary.actions.count == 2)
    }

    @Test("SEO-285 V3 (더함) 대조군: -screen summary -state noSentences → 결산에 levels·life 칸 없음, 인생문장 아님")
    func noSentencesHasNoLevels() async {
        let launch = ScreenLaunch(.summary, state: .noSentences)
        await launch.open()
        let model = Self.summaryModel(launch)

        await model.onAppear()

        #expect(!model.wrapPages.contains(.levels))
        #expect(!model.wrapPages.contains(.life))
        #expect(model.isLifeLevel == false)
    }

    // MARK: - V6 실행 인자와 카탈로그

    @Test(
        "SEO-285 V6 -state wrap이 읽히고, 카탈로그에 summary wrap 줄이 있다"
    )
    func catalogHasProductionEntries() {
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "summary", "-state", "wrap"]) == .wrap)
        let entries = ScreenCatalog.entries
        #expect(entries.contains { $0.screen == .summary && $0.state == .wrap })
    }

    // MARK: - 도우미

    /// 실제 화면(`SessionFlowView`)처럼 앱의 의존성으로 만든 독서 끝 요약 모델.
    private static func summaryModel(_ launch: ScreenLaunch) -> SummaryModel {
        SummaryModel(
            sessionId: ScreenLaunch.sessionId,
            summaryAPI: launch.appModel.sessionSummaryAPI,
            sessionAPI: launch.appModel.sessionReadingAPI,
            store: launch.appModel.dataStore,
            onClose: { _ in }
        )
    }
}
