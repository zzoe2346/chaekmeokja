import APIClient
import DesignSystem
import Foundation
import Testing

@testable import Chaekmeokja

/// 문장 상세 "내 감상" 칸(SEO-207): 울림, 감정 칩, 다시 열기.
@Suite
@MainActor
struct HighlightFeelingTests {
    private typealias Fixtures = FeelingFixtures

    /// 화면이 그리는 울림 슬라이더.
    private static func slider(_ model: HighlightDetailModel) -> DSLevelSlider.Parts {
        DSLevelSlider(
            levels: FeelingCopy.levels, selection: model.feelingRating,
            copy: DSLevelSlider.Copy(unselected: "fake-unselected", accessibilityLabel: "fake-label")
        ) { _ in }.parts
    }

    @Test(
        "SEO-207 V10 감상 없는 문장을 열면 → 울림 1 스쳐 감(기본값, SEO-260), 슬라이더 손잡이 있음·채운 눈금 1·눈금 5개, 감정 0개, 한 줄 감상 \"\", 칩 8개 위로 깨달음 공감 설렘 감탄 반성 의문 결심, PUT 0번"
    )
    func emptyFeelingHasNoDefaults() async throws {
        let harness = HighlightFeelingHarness(server: FeelingFakeHighlightServer(Fixtures.detail()))

        await harness.model.onAppear()

        let model = harness.model
        #expect(model.phase == .loaded)
        #expect(model.feelingRating == 1)
        #expect(model.feelingEmotions == [])
        #expect(model.feelingMemo == "")
        let slider = Self.slider(model)
        #expect(slider.title == "스쳐 감")
        #expect(slider.showsThumb)
        #expect(slider.filledTickCount == 1)
        #expect(slider.tickCount == 5)
        #expect(
            model.feelingEmotionChoices == [
                .comfort, .insight, .empathy, .excitement, .awe, .reflection, .question, .resolve,
            ])
        #expect(
            model.feelingEmotionChoices.map { FeelingCopy.emotionTitle($0) } == [
                "위로", "깨달음", "공감", "설렘", "감탄", "반성", "의문", "결심",
            ])
        #expect(harness.server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-207 V11 울림 4 고름 → 바로 4, 슬라이더 새겨짐·오래 기억하고 싶음, PUT 본문 (4, [], \"\"). 대조군: 다시 1 고름 → 스쳐 감·읽고 지나감, PUT (1, [], \"\"), 서버 울림 1",
        .timeLimit(.minutes(1))
    )
    func selectRatingShowsLevelAndSaves() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model
        server.hold(.feeling, call: 1)

        let first = Task { await model.selectRating(4) }
        await server.arrival(.feeling, calls: 1)
        // 응답 전에 화면이 먼저 바뀐다.
        #expect(model.feelingRating == 4)
        let pending = Self.slider(model)
        #expect(pending.title == "새겨짐")
        #expect(pending.meaning == "오래 기억하고 싶음")
        #expect(pending.filledTickCount == 4)
        #expect(pending.showsThumb)
        server.release(.feeling, call: 1)
        await first.value

        #expect(server.feelingCalls == [FeelingCall(id: "hl_1", rating: 4, emotions: [], memo: "")])
        #expect(model.feelingRating == 4)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 4)

        await model.selectRating(1)

        let low = Self.slider(model)
        #expect(low.title == "스쳐 감")
        #expect(low.meaning == "읽고 지나감")
        #expect(low.filledTickCount == 1)
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: ""))
        #expect(server.callCount(.feeling) == 2)
        #expect(server.serverFeeling(id: "hl_1")?.rating == 1)
        #expect(!model.isFeelingErrorPresented)
    }

    @Test(
        "SEO-207 V12 울림 안 고르고 결심, 위로 고름 → 감정 [결심, 위로], PUT 2번 모두 rating 1(기본 스쳐 감, SEO-260), 서버 울림 1·감정 2개. 위로 다시 누름 → [결심]. 대조군: 결심도 끔 → 감정 0개, 감상은 울림 1로 남음"
    )
    func emotionsAreMultiSelectWithoutRating() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        await harness.model.onAppear()
        let model = harness.model

        await model.toggleEmotion(.resolve)
        await model.toggleEmotion(.comfort)

        #expect(model.feelingRating == 1)
        #expect(model.feelingEmotions == [.resolve, .comfort])
        #expect(
            server.feelingCalls == [
                FeelingCall(id: "hl_1", rating: 1, emotions: [.resolve], memo: ""),
                FeelingCall(id: "hl_1", rating: 1, emotions: [.resolve, .comfort], memo: ""),
            ])
        #expect(server.serverFeeling(id: "hl_1")?.rating == 1)
        #expect(server.serverFeeling(id: "hl_1")?.emotions == [.resolve, .comfort])

        // 고른 칩을 다시 누르면 끈다.
        await model.toggleEmotion(.comfort)

        #expect(model.feelingEmotions == [.resolve])
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 1, emotions: [.resolve], memo: ""))

        // 대조군: 감정을 다 꺼도 울림이 늘 있어 감상은 울림 1로 남는다(SEO-260).
        await model.toggleEmotion(.resolve)

        #expect(model.feelingEmotions == [])
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 1, emotions: [], memo: ""))
        #expect(server.serverFeeling(id: "hl_1")?.rating == 1)
        #expect(harness.store.highlightDetail(id: "hl_1")?.feeling?.rating == 1)
        #expect(server.callCount(.feeling) == 4)
        #expect(!model.isFeelingErrorPresented)
    }

    @Test(
        "SEO-207 V13 서버에 감상(4, [깨달음, 감탄], \"다시 읽고 싶다\")이 있는 문장을 열면 → 울림 4·새겨짐, 감정 [insight, awe], 한 줄 감상 그대로. 대조군: 감상 없는 hl_2 → 1(스쳐 감), [], \"\""
    )
    func openShowsSavedFeeling() async throws {
        let server = FeelingFakeHighlightServer(
            Fixtures.detail(
                id: "hl_1",
                feeling: Fixtures.feeling(rating: 4, emotions: [.insight, .awe], memo: "다시 읽고 싶다")),
            Fixtures.detail(id: "hl_2", text: "새는 알에서 나오려고 투쟁한다")
        )
        let saved = HighlightFeelingHarness(server: server, id: "hl_1")

        await saved.model.onAppear()

        #expect(saved.model.feelingRating == 4)
        #expect(Self.slider(saved.model).title == "새겨짐")
        #expect(saved.model.feelingEmotions == [.insight, .awe])
        #expect(saved.model.feelingMemo == "다시 읽고 싶다")
        #expect(saved.store.highlightDetail(id: "hl_1")?.feeling?.memo == "다시 읽고 싶다")

        let empty = HighlightFeelingHarness(server: server, id: "hl_2")
        await empty.model.onAppear()

        #expect(empty.model.feelingRating == 1)
        #expect(empty.model.feelingEmotions == [])
        #expect(empty.model.feelingMemo == "")
        #expect(server.detailIDs == ["hl_1", "hl_2"])
        #expect(server.callCount(.feeling) == 0)
    }

    @Test(
        "SEO-207 V14 울림 5, 감정 공감, 한 줄 감상 \"평생 가져갈 문장\" 저장 뒤 다시 열면 → 같은 DataStore로도, 새 DataStore(GET)로도 5·[empathy]·\"평생 가져갈 문장\". 대조군: 저장 전에 연 화면은 1·[]·\"\""
    )
    func reopenShowsSavedFeeling() async throws {
        let server = FeelingFakeHighlightServer(Fixtures.detail())
        let harness = HighlightFeelingHarness(server: server)
        let before = harness.openFresh()
        await before.onAppear()
        #expect(before.feelingRating == 1)
        #expect(before.feelingEmotions == [])
        #expect(before.feelingMemo == "")

        await harness.model.onAppear()
        await harness.model.selectRating(5)
        await harness.model.toggleEmotion(.empathy)
        harness.model.setFeelingMemo("평생 가져갈 문장")
        await harness.model.saveFeelingMemo()
        #expect(server.feelingCalls.last == FeelingCall(id: "hl_1", rating: 5, emotions: [.empathy], memo: "평생 가져갈 문장"))

        // 뒤로 갔다 다시 들어옴(같은 DataStore).
        let again = harness.open()
        await again.onAppear()
        #expect(again.feelingRating == 5)
        #expect(again.feelingEmotions == [.empathy])
        #expect(again.feelingMemo == "평생 가져갈 문장")

        // 앱을 다시 켬(새 DataStore, 서버에서 받음).
        let fresh = harness.openFresh()
        await fresh.onAppear()
        #expect(fresh.feelingRating == 5)
        #expect(fresh.feelingEmotions == [.empathy])
        #expect(fresh.feelingMemo == "평생 가져갈 문장")
    }
}
