import Foundation
import Testing

/// 오늘의 문장·문장 상세·해보기 상세·서재가 SEO-233의 부품과 모양을 쓰는지 소스(주석 뺌)로 본다.
/// 화면 모델로 볼 값이 없는 것만 여기서 본다. 동작과 문구는 `ReviewCardTodaySentenceTests`, `HighlightEditPageTests`.
@Suite
struct TodaySentenceSourceTests {
    /// `.dsBottomBar { }`와 `.dsBottomBar(animating:) { }` 꾸밈.
    static let bottomBarModifier = #"\.dsBottomBar\s*[({]"#

    @Test(
        "SEO-233 V4 ReviewCardView(주석 뺌) → .dsBottomBar 0번, .reviewCardDismiss 1번(위 막대 닫기), Button(role: .close) 1번 이상 / 대조군: 같은 셈이 아래 바·닫기 버튼 표본은 찾고 주석 속 이름은 안 셈"
    )
    func reviewCardHasNoBottomCloseButton() throws {
        let review = try Self.screen("ReviewCard/ReviewCardView.swift")

        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: review) == 0)
        #expect(DSSource.count(of: ".reviewCardDismiss", in: review) == 1)
        #expect(DSSource.count(of: "Button(role: .close)", in: review) >= 1)

        // 대조군: 아래 "닫기" 버튼과 지움 상태의 "닫기" 버튼 표본은 센다. 주석은 세지 않는다.
        let bottom = """
            .dsBottomBar {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
            }
            DSEmptyState(title: title, systemImage: "trash") {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
            }
            """
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: bottom) == 1)
        #expect(DSSource.count(of: ".reviewCardDismiss", in: bottom) == 2)
        let commented = DSSource.code("// .dsBottomBar { Button(String(localized: .reviewCardDismiss)) }\nText(a)")
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: commented) == 0)
        #expect(DSSource.count(of: ".reviewCardDismiss", in: commented) == 0)
    }

    @Test(
        "SEO-233 V5 따옴표: ReviewCardView에 SentenceCard( 1번 이상과 quoted: true, HighlightDetailView에 SentenceCard( 1번 이상과 quoted: false, ActionDetailView에 SentenceCard( 1번 이상과 .standalone / 대조군: MySentenceCard( 표본은 SentenceCard(로 안 셈"
    )
    func sentenceCardsQuotedPerScreen() throws {
        let review = try Self.screen("ReviewCard/ReviewCardView.swift")
        let detail = try Self.screen("HighlightDetail/HighlightDetailView.swift")
        let action = try Self.screen("ActionDetail/ActionDetailView.swift")

        #expect(DSSource.callCount(of: "SentenceCard", in: review) >= 1, "ReviewCardView")
        #expect(DSSource.count(of: "quoted: true", in: review) >= 1, "ReviewCardView")
        #expect(DSSource.callCount(of: "SentenceCard", in: detail) >= 1, "HighlightDetailView")
        #expect(DSSource.count(of: "quoted: false", in: detail) >= 1, "HighlightDetailView")
        #expect(DSSource.callCount(of: "SentenceCard", in: action) >= 1, "ActionDetailView")
        #expect(DSSource.count(of: ".standalone", in: action) >= 1, "ActionDetailView")

        // 대조군: 부품 호출 표본은 찾고, 앞에 글자가 붙은 이름과 주석은 세지 않는다.
        let sample = "SentenceCard(text: text, source: source, timeText: d, placement: .standalone, showAllTitle: nil)"
        #expect(DSSource.callCount(of: "SentenceCard", in: sample) == 1)
        #expect(DSSource.count(of: ".standalone", in: sample) == 1)
        #expect(DSSource.callCount(of: "SentenceCard", in: "MySentenceCard(row: row)") == 0)
        let commented = DSSource.code("// SentenceCard(text: t, quoted: false)\nText(t)")
        #expect(DSSource.callCount(of: "SentenceCard", in: commented) == 0)
        #expect(DSSource.count(of: "quoted: false", in: commented) == 0)
    }

    @Test(
        "SEO-233 V1 LibraryView(주석 뺌) → TodaySentenceCard( 1번 이상, 손으로 깐 DSColor.brandTint 0번, TodaySentenceCard 소스에 Button 1번 이상 / 대조군: 같은 셈이 손으로 깐 카드 표본의 DSColor.brandTint를 찾음"
    )
    func libraryUsesTodaySentenceCard() throws {
        let library = try Self.screen("Library/LibraryView.swift")

        #expect(DSSource.callCount(of: "TodaySentenceCard", in: library) >= 1)
        #expect(DSSource.count(of: "DSColor.brandTint", in: library) == 0)

        // 카드 전체가 버튼 하나다.
        let card = DSSource.code(
            try String(
                contentsOf: DSSource.componentsURL.appendingPathComponent("TodaySentenceCard.swift"), encoding: .utf8))
        #expect(DSSource.wordCount(of: "Button", in: card) >= 1)

        // 대조군: 지금 서재가 손으로 깐 면 표본은 찾는다.
        let handmade = ".background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))"
        #expect(DSSource.count(of: "DSColor.brandTint", in: handmade) == 1)
        #expect(DSSource.callCount(of: "TodaySentenceCard", in: "TodaySentenceCard(title: t, text: s)") == 1)
    }

    @Test(
        "SEO-233 V6 HighlightEditSheet(주석 뺌) → .keyboardType(.numberPad) 1번 이상, HighlightDetailView → highlightPageAlertTitle 0번 / 대조군: 같은 셈이 쪽수 알림창 표본을 찾음"
    )
    func pageFieldMovesIntoEditSheet() throws {
        let sheet = try Self.screen("HighlightDetail/HighlightEditSheet.swift")
        let detail = try Self.screen("HighlightDetail/HighlightDetailView.swift")

        #expect(DSSource.count(of: ".keyboardType(.numberPad)", in: sheet) >= 1)
        #expect(DSSource.count(of: "highlightPageAlertTitle", in: detail) == 0)

        // 대조군: 알림창 쪽수 입력 표본은 찾는다.
        let alert = """
            .alert(String(localized: .highlightPageAlertTitle), isPresented: $model.isPageAlertPresented) {
                TextField(String(localized: .highlightPagePlaceholder), text: $model.pageText)
                    .keyboardType(.numberPad)
            }
            """
        #expect(DSSource.count(of: "highlightPageAlertTitle", in: alert) == 1)
        #expect(DSSource.count(of: ".keyboardType(.numberPad)", in: alert) == 1)
    }

    // MARK: - 소스 읽기

    /// `ios/Chaekmeokja/Features/` 기준 경로의 화면 소스(주석 뺌, 문자열은 둠).
    private static func screen(_ path: String) throws -> String {
        DSSource.code(try DSSource.read("Chaekmeokja/Features/" + path))
    }
}
