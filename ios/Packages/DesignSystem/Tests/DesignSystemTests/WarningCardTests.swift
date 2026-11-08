import DesignSystem
import Testing

@MainActor
@Suite
struct WarningCardTests {
    @Test("IOS-09 V19 흐림과 인식 실패는 정한 아이콘, 주요 버튼 \"다시 찍기\" 하나와 정한 보조 버튼을 갖는다")
    func iconAndButtons() {
        let blurry = card(.blurry).parts
        #expect(blurry.iconSymbol == "exclamationmark.triangle")
        #expect(blurry.primary.title == "다시 찍기")
        #expect(blurry.secondaries.map(\.title) == ["그대로 쓰기"])
        #expect(!blurry.secondaries.contains { $0.title == "다시 찍기" })

        let unreadable = card(.unreadable).parts
        #expect(unreadable.iconSymbol == "eye.slash")
        #expect(unreadable.primary.title == "다시 찍기")
        #expect(unreadable.secondaries.map(\.title) == ["직접 입력하기", "건너뛰기"])
        #expect(!unreadable.secondaries.contains { $0.title == "다시 찍기" })
    }

    @Test("IOS-09 V25 .unreadable에서 \"다시 찍기\"를 누르면 onPrimary 1번, 보조 동작 0번이고 \"건너뛰기\"를 누르면 그 보조 동작 1번, onPrimary 0번이다")
    func taps() throws {
        var primaries = 0
        var secondaries: [WarningCard.Secondary] = []
        let parts = WarningCard(
            kind: .unreadable,
            onPrimary: { primaries += 1 },
            onSecondary: { secondaries.append($0) }
        ).parts

        #expect(parts.primary.title == "다시 찍기")
        parts.primary.perform()
        #expect(primaries == 1)
        #expect(secondaries.isEmpty)

        primaries = 0
        let skip = try #require(parts.secondaries.first { $0.title == "건너뛰기" })
        skip.perform()
        #expect(secondaries == [.skip])
        #expect(primaries == 0)
    }

    private func card(_ kind: WarningCard.Kind) -> WarningCard {
        WarningCard(kind: kind, onPrimary: {}, onSecondary: { _ in })
    }
}
