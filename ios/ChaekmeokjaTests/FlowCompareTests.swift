import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 개발 도구에서 독서 마침 흐름의 시제품과 프로덕션 화면을 단계마다 나란히 여는 것(SEO-285).
/// 프로덕션 화면은 `ScreenLaunch`의 가짜 데이터로 열고, 실제 화면처럼 `appModel`의 의존성으로 화면 모델을 만든다.
@MainActor
@Suite
struct FlowCompareTests {
    // MARK: - V1 개발 도구의 단계 줄

    @Test(
        "SEO-285 V1 비교 단계 → 울림 장, 인생문장 순간, 결산 장 순서 3줄. 시제품 시작은 feeling, life, wrap이고 프로덕션은 feelingStep standard, feelingStep lifeMoment, summary wrap"
    )
    func stagesListThreeRows() {
        #expect(FlowCompareStage.allCases == [.feeling, .lifeMoment, .wrap])
        #expect(FlowCompareStage.allCases.map(\.title) == ["울림 장", "인생문장 순간", "결산 장"])
        #expect(FlowCompareStage.allCases.map(\.prototypeStart) == [.feeling, .life, .wrap])
        #expect(FlowCompareStage.allCases.map(\.productionScreen) == [.feelingStep, .feelingStep, .summary])
        #expect(FlowCompareStage.allCases.map(\.productionState) == [.standard, .lifeMoment, .wrap])
        #expect(Set(FlowCompareStage.allCases.map(\.id)).count == 3)
    }

    @Test(
        "SEO-285 V1 단계마다 openProduction → 넘겨받은 프로덕션 열기가 그 단계의 화면·상태로 1번, 시제품 열기 0번, 로그아웃 0번, .main 그대로. 부르기 전 → 0번"
    )
    func openProductionCallsClosureOnce() async throws {
        for stage in FlowCompareStage.allCases {
            let harness = DevToolsHarness()
            defer { harness.tearDown() }
            await harness.appModel.start()
            try #require(harness.appModel.state == .main)
            let opener = FlowCompareOpener()
            let tools = Self.tools(harness, opener: opener)
            #expect(opener.productions.isEmpty)

            tools.openProduction(stage)

            #expect(opener.productions.count == 1, "\(stage.title)")
            #expect(opener.productions.first?.screen == stage.productionScreen, "\(stage.title)")
            #expect(opener.productions.first?.state == stage.productionState, "\(stage.title)")
            #expect(opener.prototypeStarts.isEmpty, "\(stage.title)")
            #expect(harness.authAPI.events.isEmpty, "\(stage.title)")
            #expect(harness.appModel.state == .main, "\(stage.title)")
        }
    }

    @Test("SEO-285 V1 (더함) 단계의 시제품 열기 → 시제품 열기가 그 단계의 시작으로 1번, 프로덕션 열기 0번")
    func openPrototypeForStage() async throws {
        for stage in FlowCompareStage.allCases {
            let harness = DevToolsHarness()
            defer { harness.tearDown() }
            let opener = FlowCompareOpener()
            let tools = Self.tools(harness, opener: opener)

            await tools.openPrototype(stage.prototypeStart)

            #expect(opener.prototypeStarts == [stage.prototypeStart], "\(stage.title)")
            #expect(opener.productions.isEmpty, "\(stage.title)")
        }
    }

    // MARK: - V2 프로덕션 울림 장

    @Test(
        "SEO-285 V2 -screen feelingStep 가짜에서 첫 문장 기둥을 3에 놓음 → 저장되어 감상 rating 3, 칩·다음 버튼이 보이고 인생문장 순간 nil. 세 문장은 본문이 서로 다르다"
    )
    func feelingStepSavesRelease() async throws {
        let launch = ScreenLaunch(.feelingStep)
        await launch.open()
        let model = Self.feelingModel(launch)
        await model.onAppear()
        #expect(model.currentItem?.id == "hl_1")

        await model.release(DSLightPillar.Release(before: nil, after: 3))

        #expect(launch.appModel.dataStore.highlightDetail(id: "hl_1")?.feeling?.rating == 3)
        #expect(model.showsNextButton)
        #expect(model.showsEmotions)
        #expect(model.pillarSelection == 3)
        #expect(model.lifeMoment == nil)

        var texts: [String] = []
        for id in ScreenLaunch.feelingHighlightIds {
            let detail = try await launch.appModel.highlightDetailAPI.detail(id: id)
            texts.append(detail.text)
        }
        #expect(Set(texts).count == 3, "세 문장 본문: \(texts)")
    }

    @Test("SEO-285 V2 -screen feelingStep 가짜에서 첫 문장 기둥을 5에 놓음 → 저장되어 rating 5, 인생문장 순간 hl_1, 성공 햅틱 1번")
    func feelingStepFiveShowsLifeMoment() async throws {
        let launch = ScreenLaunch(.feelingStep)
        await launch.open()
        let model = Self.feelingModel(launch)
        await model.onAppear()

        await model.release(DSLightPillar.Release(before: nil, after: 5))

        #expect(launch.appModel.dataStore.highlightDetail(id: "hl_1")?.feeling?.rating == 5)
        #expect(model.lifeMoment?.id == "hl_1")
        #expect(model.lifeMomentFeedbackCount == 1)
    }

    @Test("SEO-285 V2 (더함) -screen feelingStep -state withFeeling에서 첫 문장 기둥을 2에 놓음 → 저장되어 rating 2, 칩·다음 버튼이 보임")
    func feelingStepWithFeelingSavesRelease() async throws {
        let launch = ScreenLaunch(.feelingStep, state: .withFeeling)
        await launch.open()
        let model = Self.feelingModel(launch)
        await model.onAppear()
        let before = launch.appModel.dataStore.highlightDetail(id: "hl_1")?.feeling?.rating

        await model.release(DSLightPillar.Release(before: before, after: 2))

        #expect(launch.appModel.dataStore.highlightDetail(id: "hl_1")?.feeling?.rating == 2)
        #expect(model.showsNextButton)
        #expect(model.showsEmotions)
    }

    @Test(
        "SEO-285 V2 -screen feelingStep -state lifeMoment → 울림 장 하나만 열리고 인생문장 순간 hl_1, 저장된 rating 5. 대조군: standard → 앱 루트에 울림 장 세션, 따로 연 울림 장 모델 없음"
    )
    func lifeMomentStateOpensMoment() async throws {
        let launch = ScreenLaunch(.feelingStep, state: .lifeMoment)
        await launch.open()

        #expect(launch.content == .alone(.feelingStep))
        let model = try #require(launch.feelingStepModel)
        #expect(model.lifeMoment != nil)
        #expect(model.lifeMoment?.id == "hl_1")
        #expect(launch.appModel.dataStore.highlightDetail(id: "hl_1")?.feeling?.rating == 5)

        // 대조군
        let standard = ScreenLaunch(.feelingStep)
        await standard.open()
        #expect(standard.content == .root)
        #expect(standard.feelingStepModel == nil)
        let isFeeling =
            if case .feeling(let sessionId, _, _) = standard.appModel.presentedSession {
                sessionId == ScreenLaunch.sessionId
            } else {
                false
            }
        #expect(isFeeling)
    }

    // MARK: - V3 프로덕션 결산 장

    @Test(
        "SEO-285 V3 -screen summary -state wrap → 결산 장 4장(time, levels, life, actions), 인생문장 금색, 문장 2개 이상 중 울림 있는 문장 2개 이상·5단계 1개 이상, 해보기 2개"
    )
    func wrapStateShowsAllPages() async throws {
        let launch = ScreenLaunch(.summary, state: .wrap)
        await launch.open()
        #expect(launch.appModel.presentedSession == .summary(sessionId: ScreenLaunch.sessionId))
        let model = Self.summaryModel(launch)

        await model.onAppear()

        #expect(model.wrapPages == [.time, .levels, .life, .actions])
        #expect(model.isLifeSentenceGold == true)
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

    @Test("SEO-285 V3 (더함) 대조군: -screen summary -state noSentences → 결산 장에 levels·life 장 없음, 금색 아님")
    func noSentencesHasNoLevels() async {
        let launch = ScreenLaunch(.summary, state: .noSentences)
        await launch.open()
        let model = Self.summaryModel(launch)

        await model.onAppear()

        #expect(!model.wrapPages.contains(.levels))
        #expect(!model.wrapPages.contains(.life))
        #expect(model.isLifeSentenceGold == false)
    }

    // MARK: - V6 실행 인자와 카탈로그

    @Test(
        "SEO-285 V6 -state lifeMoment, -state wrap이 읽히고, 카탈로그에 feelingStep lifeMoment, summary wrap 줄이 있다. 단계마다 프로덕션 화면·상태 줄이 카탈로그에 있다"
    )
    func catalogHasProductionEntries() {
        let lifeMoment = ["Chaekmeokja", "-screen", "feelingStep", "-state", "lifeMoment"]
        #expect(ScreenState(arguments: lifeMoment) == .lifeMoment)
        #expect(ScreenState(arguments: ["Chaekmeokja", "-screen", "summary", "-state", "wrap"]) == .wrap)
        let entries = ScreenCatalog.entries
        #expect(entries.contains { $0.screen == .feelingStep && $0.state == .lifeMoment })
        #expect(entries.contains { $0.screen == .summary && $0.state == .wrap })
        for stage in FlowCompareStage.allCases {
            #expect(
                entries.contains { $0.screen == stage.productionScreen && $0.state == stage.productionState },
                "\(stage.title)의 프로덕션 줄이 카탈로그에 없다")
        }
    }

    // MARK: - 도우미

    private static func tools(_ harness: DevToolsHarness, opener: FlowCompareOpener) -> DevToolsModel {
        DevToolsModel(
            appModel: harness.appModel,
            dataStore: harness.appModel.dataStore,
            defaults: harness.defaults,
            openCatalog: {},
            openPrototype: { request in opener.prototypeStarts.append(request.start) },
            openProduction: { screen, state in opener.productions.append((screen, state)) }
        )
    }

    /// 실제 화면(`SessionFlowView`)처럼 앱의 `DataStore`로 만든 울림 장 모델.
    private static func feelingModel(_ launch: ScreenLaunch) -> FeelingStepModel {
        FeelingStepModel(
            sessionId: ScreenLaunch.sessionId,
            highlightIds: ScreenLaunch.feelingHighlightIds,
            next: .action,
            store: launch.appModel.dataStore,
            onRoute: { _ in }
        )
    }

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

/// 개발 도구가 부른 시제품·프로덕션 열기를 남긴다.
@MainActor
private final class FlowCompareOpener {
    var prototypeStarts: [ProtoStart] = []
    var productions: [(screen: Screen, state: ScreenState)] = []
}
