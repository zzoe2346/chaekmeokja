import APIClient
import DesignSystem
import Foundation
import SwiftUI
import Testing

@testable import Chaekmeokja

/// 울림 장이 기둥을 끄는 동안 손가락을 따라 바뀌는지(SEO-284): 단계 이름, 아래 빛, 문장 단어, 금색, 놓은 뒤 정리.
/// 기둥 높이 330, 단계 5개. 손가락 y와 채움: y 297(1단계), 231(2), 165(3, 채움 0.5), 99(4, 0.7), 33(5, 0.9), 0(5, 1).
@MainActor
@Suite
struct FeelingStepLiveEffectsTests {
    private typealias Fixtures = FeelingStepFixtures
    private typealias Word = FeelingStepModel.Word

    private static let height: CGFloat = 330

    @Test(
        "SEO-284 V1 hl_2에서 기둥을 끄는 동안 y 231→99 → 단계 이름·뜻이 머묾(잠깐 멈춰 다시 읽음)→새겨짐(오래 기억하고 싶음)으로 바로 바뀜. 대조군: 놓기 전 칩·다음 버튼 없음, pillarSelection nil, PUT 0번"
    )
    func levelNameFollowsFingerWhileDragging() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)

        #expect(model.displayedLevel == nil)

        tracking.drag(toY: 231, height: Self.height)
        model.track(tracking)

        #expect(model.displayedLevel == 2)
        #expect(model.levelName == "머묾")
        #expect(model.levelMeaning == "잠깐 멈춰 다시 읽음")

        tracking.drag(toY: 99, height: Self.height)
        model.track(tracking)

        #expect(model.displayedLevel == 4)
        #expect(model.levelName == "새겨짐")
        #expect(model.levelMeaning == "오래 기억하고 싶음")

        // 대조군: 놓기 전에는 칩과 다음 버튼이 나오지 않고 저장도 없다.
        #expect(model.showsEmotions == false)
        #expect(model.showsNextButton == false)
        #expect(model.pillarSelection == nil)
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-284 V10 (더함) 끄는 중이 아닌 Tracking(isDragging false)을 넘김 → 무시해 단계 nil, 채움 0, 단계 이름 nil. 대조군: y 165로 끄는 중이면 단계 3·채움 0.5"
    )
    func idleTrackingIsIgnored() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model

        model.track(DSLightPillar.Tracking(selection: nil, count: 5))

        #expect(model.displayedLevel == nil)
        #expect(model.fillProgress == 0)
        #expect(model.levelName == nil)

        // 대조군: 끄는 중이면 따른다.
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        tracking.drag(toY: 165, height: Self.height)
        model.track(tracking)

        #expect(model.displayedLevel == 3)
        #expect(Self.isClose(model.fillProgress, 0.5))
    }

    @Test(
        "SEO-284 V2 아래 빛 → 안 고름이면 크기 0.35·짙기 0. 끄는 동안 y 165(채움 0.5)면 크기 1.025·짙기 0.5, y 0(채움 1)이면 크기 1.7·짙기 0.75. 놓기 전 저장 0번"
    )
    func glowFollowsFillWhileDragging() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)

        #expect(model.fillProgress == 0)
        #expect(Self.isClose(model.glowScale, 0.35))
        #expect(model.glowOpacity == 0)

        tracking.drag(toY: 165, height: Self.height)
        model.track(tracking)

        #expect(Self.isClose(model.fillProgress, 0.5))
        #expect(Self.isClose(model.glowScale, 1.025))
        #expect(Self.isClose(model.glowOpacity, 0.5))

        tracking.drag(toY: 0, height: Self.height)
        model.track(tracking)

        #expect(Self.isClose(model.fillProgress, 1))
        #expect(Self.isClose(model.glowScale, 1.7))
        #expect(Self.isClose(model.glowOpacity, 0.75))
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-284 V3 hl_2(단어 5개) 끄는 동안 y 165(채움 0.5) → 앞 3개 lit·뒤 2개 dim, y 99(0.7) → 앞 4개 lit, y 33(5단계) → 5개 모두 gold. 대조군: 안 고른 장은 모두 dim, 놓고 넘긴 둘째 장 hl_3(단어 4개)도 모두 dim"
    )
    func sentenceWordsLightUpWithFill() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        let texts = ["작은", "습관이", "큰", "차이를", "만든다"]

        // 대조군: 안 고른 장은 모두 흐리다.
        #expect(model.sentenceWords == texts.map { Word(text: $0, tone: .dim) })

        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        tracking.drag(toY: 165, height: Self.height)
        model.track(tracking)

        #expect(
            model.sentenceWords == [
                Word(text: "작은", tone: .lit),
                Word(text: "습관이", tone: .lit),
                Word(text: "큰", tone: .lit),
                Word(text: "차이를", tone: .dim),
                Word(text: "만든다", tone: .dim),
            ])

        tracking.drag(toY: 99, height: Self.height)
        model.track(tracking)

        #expect(
            model.sentenceWords == [
                Word(text: "작은", tone: .lit),
                Word(text: "습관이", tone: .lit),
                Word(text: "큰", tone: .lit),
                Word(text: "차이를", tone: .lit),
                Word(text: "만든다", tone: .dim),
            ])

        tracking.drag(toY: 33, height: Self.height)
        model.track(tracking)

        #expect(model.sentenceWords == texts.map { Word(text: $0, tone: .gold) })

        // 대조군: 놓고 넘긴 다음 장은 아직 안 골라 모두 흐리다.
        let released = tracking.release()
        let release = try #require(released)
        model.track(tracking)
        await model.release(release)
        model.closeLifeMoment()
        model.next()

        #expect(model.currentItem?.id == "hl_3")
        #expect(
            model.sentenceWords == ["새는", "알에서", "나오려고", "투쟁한다"].map { Word(text: $0, tone: .dim) })
    }

    @Test(
        "SEO-284 V4 5단계 금색 → nameColor·nextTint(isLife: true)는 DSColor.lifeGold, false면 ink·action. 끄는 동안 y 33(5단계)이면 isLifeLevel true. 대조군: y 99(4단계)면 false, lifeGold는 ink·action과 다름"
    )
    func lifeLevelIsGold() async throws {
        #expect(FeelingStepView.nameColor(isLife: true) == DSColor.lifeGold)
        #expect(FeelingStepView.nextTint(isLife: true) == DSColor.lifeGold)
        #expect(FeelingStepView.nameColor(isLife: false) == DSColor.ink)
        #expect(FeelingStepView.nextTint(isLife: false) == DSColor.action)
        #expect(DSColor.lifeGold != DSColor.ink)
        #expect(DSColor.lifeGold != DSColor.action)

        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)

        #expect(model.isLifeLevel == false)

        tracking.drag(toY: 33, height: Self.height)
        model.track(tracking)

        #expect(model.isLifeLevel)
        #expect(model.levelName == "인생문장")

        // 대조군: 4단계는 금색이 아니다.
        tracking.drag(toY: 99, height: Self.height)
        model.track(tracking)

        #expect(model.isLifeLevel == false)
        #expect(model.levelName == "새겨짐")

        // 놓은 4단계도 금색이 아니다.
        let released = tracking.release()
        let release = try #require(released)
        model.track(tracking)
        await model.release(release)

        #expect(model.pillarSelection == 4)
        #expect(model.isLifeLevel == false)
    }

    @Test(
        "SEO-284 V8 hl_2에서 y 231→99로 끄는 동안 PUT 0번, 놓으면 → PUT 1번(rating 4), 단계 4·채움 0.8, 칩·다음 버튼 보임. 다시 y 297로 끄면 단계 1(스쳐 감)이지만 pillarSelection 4·PUT 1번 그대로"
    )
    func releaseAfterTrackingSettlesAndSavesOnce() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)

        tracking.drag(toY: 231, height: Self.height)
        model.track(tracking)
        tracking.drag(toY: 99, height: Self.height)
        model.track(tracking)

        #expect(harness.server.callCount(.feeling) == 0)

        let released = tracking.release()
        let release = try #require(released)
        model.track(tracking)
        await model.release(release)

        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 4, emotions: [], memo: "")])
        #expect(model.displayedLevel == 4)
        #expect(model.pillarSelection == 4)
        #expect(Self.isClose(model.fillProgress, 0.8))
        #expect(model.levelName == "새겨짐")
        #expect(model.showsEmotions)
        #expect(model.showsNextButton)
        #expect(model.lifeMoment == nil)

        // 놓은 뒤 다시 끌면 화면은 손가락을 따르지만 저장은 놓을 때만.
        tracking.drag(toY: 297, height: Self.height)
        model.track(tracking)

        #expect(model.displayedLevel == 1)
        #expect(model.levelName == "스쳐 감")
        #expect(model.pillarSelection == 4)
        #expect(harness.server.callCount(.feeling) == 1)
    }

    @Test(
        "SEO-284 V11 (더함) 끄는 동안 5단계(y 33)에 머물러도 → 인생문장 순간 nil, 햅틱 0번, PUT 0번. 대조군: 놓으면 순간 hl_2, 햅틱 1번, PUT rating 5 1번"
    )
    func lifeMomentWaitsForRelease() async throws {
        let harness = await FeelingStepHarness.appeared(highlightIds: ["hl_2", "hl_3"])
        let model = harness.model
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)

        tracking.drag(toY: 33, height: Self.height)
        model.track(tracking)

        #expect(model.lifeMoment == nil)
        #expect(model.lifeMomentFeedbackCount == 0)
        #expect(harness.server.callCount(.feeling) == 0)

        // 대조군: 놓으면 순간이 나온다.
        let released = tracking.release()
        let release = try #require(released)
        model.track(tracking)
        await model.release(release)

        #expect(model.lifeMoment?.id == "hl_2")
        #expect(model.lifeMomentFeedbackCount == 1)
        #expect(harness.server.feelingCalls == [FeelingCall(id: "hl_2", rating: 5, emotions: [], memo: "")])
    }

    private static func isClose(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.001
    }
}
