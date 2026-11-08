import DesignSystem
import Testing

@MainActor
@Suite
struct ActionCardTests {
    private let phrase = "하루 10분 쓰기"
    private let source = "기록은 생각을 다시 시작하게 한다."

    @Test("IOS-08 V17 고름은 brandTint·checkmark.circle.fill, 안 고름은 surface·circle, 목록용은 surface·체크 없음, 머리말 \"오늘 해볼 것\"")
    func surfaceCheckAndHeader() {
        let selected = card(isSelected: true).parts
        #expect(selected.surface == .brandTint)
        #expect(selected.checkSymbol == "checkmark.circle.fill")
        #expect(selected.header == "오늘 해볼 것")

        let unselected = card(isSelected: false).parts
        #expect(unselected.surface == .surface)
        #expect(unselected.checkSymbol == "circle")
        #expect(unselected.header == "오늘 해볼 것")

        let listed = card(isSelected: nil).parts
        #expect(listed.surface == .surface)
        #expect(listed.checkSymbol == nil)
        #expect(listed.header == "오늘 해볼 것")
    }

    @Test("IOS-08 V18 출처 문장 \"기록은 생각을 다시 시작하게 한다.\"는 큰따옴표로 감싼 글자로 보인다")
    func quotedSource() {
        let parts = card(isSelected: true).parts
        #expect(parts.quotedSource == "\u{201C}기록은 생각을 다시 시작하게 한다.\u{201D}")
    }

    @Test("IOS-08 V24 phrase \"하루 10분 쓰기\"가 화면 글자에 있고 고르는 카드를 누르면 onToggle 1번, 목록용은 누를 곳이 없어 onToggle 0번이다")
    func phraseAndToggle() throws {
        var toggles = 0
        let choosable = ActionCard(
            phrase: phrase,
            sourceSentence: source,
            isSelected: false,
            onToggle: { toggles += 1 }
        ).parts
        #expect(choosable.phrase == "하루 10분 쓰기")

        let tap = try #require(choosable.tap)
        tap.perform()
        #expect(toggles == 1)

        var listedToggles = 0
        let listed = ActionCard(
            phrase: phrase,
            sourceSentence: source,
            isSelected: nil,
            onToggle: { listedToggles += 1 }
        ).parts
        #expect(listed.phrase == "하루 10분 쓰기")
        #expect(listed.tap == nil)
        #expect(listedToggles == 0)
    }

    private func card(isSelected: Bool?) -> ActionCard {
        ActionCard(phrase: phrase, sourceSentence: source, isSelected: isSelected)
    }
}
