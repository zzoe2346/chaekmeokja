import DesignSystem
import Testing

@MainActor
@Suite
struct WarningCardDisabledTests {
    @Test(
        "REV-08 V1 .unreadable에 disabledSecondaries [.typeManually] → 보조 [\"직접 입력하기\", \"건너뛰기\"], 켜짐 [false, true] / 없이 → [true, true]. 대조군: .blurry 기본 → [\"그대로 쓰기\"], [true], 주요 \"다시 찍기\""
    )
    func disabledSecondaries() {
        let limited = WarningCard(
            kind: .unreadable,
            disabledSecondaries: [.typeManually],
            onPrimary: {},
            onSecondary: { _ in }
        ).parts
        #expect(limited.secondaries.map(\.title) == ["직접 입력하기", "건너뛰기"])
        #expect(limited.secondaries.map(\.isEnabled) == [false, true])

        let open = WarningCard(kind: .unreadable, onPrimary: {}, onSecondary: { _ in }).parts
        #expect(open.secondaries.map(\.title) == ["직접 입력하기", "건너뛰기"])
        #expect(open.secondaries.map(\.isEnabled) == [true, true])

        // 대조군: 흐림 카드 기본 모양.
        let blurry = WarningCard(kind: .blurry, onPrimary: {}, onSecondary: { _ in }).parts
        #expect(blurry.secondaries.map(\.title) == ["그대로 쓰기"])
        #expect(blurry.secondaries.map(\.isEnabled) == [true])
        #expect(blurry.primary.title == "다시 찍기")
    }
}
