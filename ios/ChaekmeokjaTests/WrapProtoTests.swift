import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 결산을 시제품(`WrapStage`, `ProtoHaptics`)대로(WRAP-PROTO): 세기 진동, 마치기 진동, 결산 문구.
@MainActor
@Suite
struct WrapProtoTests {
    private typealias Fixtures = SummaryWrapFixtures
    private typealias Event = SummaryModel.WrapHapticEvent

    private static var allSentences: [SummaryWrapSentence] {
        [Fixtures.older] + Fixtures.thisSession
    }

    @Test(
        "WRAP-PROTO V2 읽은 시간 13분을 세어 올리면 → 0·6·12번째 칸에 tick 세 번, 끝나면 landing(4) 한 번. 번호는 1씩 오름, 끝에 shownMinutes 13",
        .timeLimit(.minutes(1))
    )
    func countUpTicksThenLands() async {
        let harness = await SummaryHarness.loaded(SummaryFixtures.summary(readSeconds: 780))
        let model = harness.model
        #expect(model.readMinutes == 13)
        let base = model.wrapHapticEvent?.number ?? 0
        let recorder = WrapHapticRecorder(model)

        await model.countUpMinutes()
        // 마지막 바뀜을 남기는 일이 메인 액터에서 돌 차례를 준다.
        await Task.yield()

        #expect(model.shownMinutes == 13)
        #expect(model.wrapHapticEvent == Event(number: base + 4, haptic: .landing(4)))
        #expect(
            recorder.events == [
                Event(number: base + 1, haptic: .tick),
                Event(number: base + 2, haptic: .tick),
                Event(number: base + 3, haptic: .tick),
                Event(number: base + 4, haptic: .landing(4)),
            ])
    }

    @Test(
        "WRAP-PROTO V3 요약을 받은 뒤 \"마치기\"를 누르면 → finish 한 번(번호 +1), 화면 닫힘. 대조군: 누르기 전에는 finish 아님. 알림을 묻는 독서도 finish 한 번"
    )
    func confirmFinishes() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        let model = harness.model
        let before = model.wrapHapticEvent

        // 대조군
        #expect(before?.haptic != .finish)

        model.confirm()

        #expect(model.wrapHapticEvent == Event(number: (before?.number ?? 0) + 1, haptic: .finish))
        #expect(harness.closes.notices == [nil])

        let asking = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions, askNotification: true),
            sentences: Self.allSentences)
        let askingBefore = asking.model.wrapHapticEvent

        asking.model.confirm()

        #expect(asking.model.wrapHapticEvent == Event(number: (askingBefore?.number ?? 0) + 1, haptic: .finish))
        #expect(asking.model.isEndSheetPresented)
    }

    @Test(
        "WRAP-PROTO V4 남긴 문장 5개 → 첫 장 아래 줄 \"문장 5개를 남겼어요\". 대조군: 남긴 문장 0개 → \"이번 독서를 마쳤어요\""
    )
    func wrapLeadText() async {
        let five = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5), sentences: Self.allSentences)

        #expect(five.model.wrapLeadText == "문장 5개를 남겼어요")

        let none = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 0), sentences: Self.allSentences)

        #expect(none.model.wrapLeadText == "이번 독서를 마쳤어요")
    }

    @Test(
        "WRAP-PROTO V7 결산 문구(머리 아래 줄, 울림 칸 제목, 인생문장 제목, 해보기 개수) → \"지난번\"·\"보다\" 없음. 대조군: 문구를 실제로 읽음(빈 글 아님)"
    )
    func noComparisonInWrapCopy() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        let model = harness.model
        let texts =
            [model.wrapLeadText, model.levelsTitle, model.lifeTitle, model.wrapActionCountText]

        // 대조군
        #expect(texts.count == 4)
        #expect(texts.allSatisfy { !$0.isEmpty })

        let comparing = texts.filter { $0.contains("지난번") || $0.contains("보다") }
        #expect(comparing.isEmpty, "\(comparing)")
    }
}
