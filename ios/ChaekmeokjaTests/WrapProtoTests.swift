import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 결산 장을 시제품(`WrapStage`, `ProtoHaptics`)대로(WRAP-PROTO): 장마다 진동, 세기 진동, 마치기 진동, 첫 장·인생문장·해보기 문구.
@MainActor
@Suite
struct WrapProtoTests {
    private typealias Fixtures = SummaryWrapFixtures
    private typealias Event = SummaryModel.WrapHapticEvent

    private static var allSentences: [SummaryWrapSentence] {
        [Fixtures.older] + Fixtures.thisSession
    }

    @Test(
        "WRAP-PROTO V1 장에 들어와 등장이 시작되면 → levels landing(2), life landing(5), actions landing(2), 같은 levels 다시 landing(2)이고 번호가 1씩 오름. 대조군: time은 진동 없음(값 그대로)"
    )
    func pageEntryHaptics() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        let model = harness.model
        let before = model.wrapHapticEvent

        // 대조군: 읽은 시간 장은 등장할 때 울리지 않는다(세기 끝에 울린다).
        model.pageDidSettle(.time)

        #expect(model.wrapHapticEvent == before)

        let base = before?.number ?? 0

        model.pageDidSettle(.levels)

        #expect(model.wrapHapticEvent == Event(number: base + 1, haptic: .landing(2)))

        model.pageDidSettle(.life)

        #expect(model.wrapHapticEvent == Event(number: base + 2, haptic: .landing(5)))

        model.pageDidSettle(.actions)

        #expect(model.wrapHapticEvent == Event(number: base + 3, haptic: .landing(2)))

        // 같은 장에 다시 들어와도 번호가 올라 다시 울린다.
        model.pageDidSettle(.levels)

        #expect(model.wrapHapticEvent == Event(number: base + 4, haptic: .landing(2)))

        model.pageDidSettle(.time)

        #expect(model.wrapHapticEvent == Event(number: base + 4, haptic: .landing(2)))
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
        "WRAP-PROTO V5 인생문장이 132쪽·울림 5·감정 깨달음·위로 → 카드 아래 조각 [\"132쪽\",\"인생문장\",\"깨달음\",\"위로\"], 조각에 \"·\" 없음. 대조군: 쪽수 없고 울림 4·감정 없음 → [\"새겨짐\"]"
    )
    func lifeMetaParts() async {
        let sentences = [
            WrapProtoSentence(
                id: "hl_a", text: "울림 3 문장", savedAt: "2026-11-27T10:10:00Z", rating: 3, page: 40,
                emotions: [.comfort]),
            WrapProtoSentence(
                id: "hl_b", text: "이번 독서의 인생문장", savedAt: "2026-11-27T10:20:00Z", rating: 5, page: 132,
                emotions: [.insight, .comfort]),
        ]
        let harness = await WrapProtoHarness.appeared(summary: Fixtures.summary(savedCount: 2), sentences: sentences)

        #expect(harness.model.lifeSentence?.id == "hl_b")
        #expect(harness.model.lifeMetaParts == ["132쪽", "인생문장", "깨달음", "위로"])
        #expect(harness.model.lifeMetaParts.allSatisfy { !$0.contains("·") })

        // 대조군: 쪽수가 없으면 쪽 조각이 없고, 감정이 없으면 울림 이름만.
        let plain = [
            WrapProtoSentence(
                id: "hl_p", text: "쪽 없는 울림 4", savedAt: "2026-11-27T11:00:00Z", rating: 4, page: nil,
                emotions: [])
        ]
        let noPage = await WrapProtoHarness.appeared(summary: Fixtures.summary(savedCount: 1), sentences: plain)

        #expect(noPage.model.lifeSentence?.id == "hl_p")
        #expect(noPage.model.lifeMetaParts == ["새겨짐"])
    }

    @Test("WRAP-PROTO V6 해보기 장 아래 안내 → \"해보면 해본 것으로 옮겨져요\"")
    func actionsNote() {
        #expect(SummaryModel.wrapActionsNote == "해보면 해본 것으로 옮겨져요")
    }

    @Test(
        "WRAP-PROTO V7 결산 장 문구(첫 장 아래 줄, 울림 장 제목, 인생문장 제목·조각, 해보기 안내) → \"지난번\"·\"보다\" 없음. 대조군: 문구를 실제로 읽음(빈 글 아님)"
    )
    func noComparisonInWrapCopy() async {
        let harness = await SummaryWrapHarness.appeared(
            summary: Fixtures.summary(savedCount: 5, actions: Fixtures.twoActions), sentences: Self.allSentences)
        let model = harness.model
        let texts =
            [model.wrapLeadText, model.levelsTitle, model.lifeTitle, SummaryModel.wrapActionsNote]
            + model.lifeMetaParts

        // 대조군
        #expect(texts.count >= 5)
        #expect(texts.allSatisfy { !$0.isEmpty })

        let comparing = texts.filter { $0.contains("지난번") || $0.contains("보다") }
        #expect(comparing.isEmpty, "\(comparing)")
    }
}
