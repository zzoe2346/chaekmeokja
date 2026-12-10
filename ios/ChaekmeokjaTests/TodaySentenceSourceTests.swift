import Foundation
import Testing

/// 오늘의 문장·문장 상세·서재에 옛 모양이 남지 않는지 소스(주석 뺌)로 본다.
/// 화면 모델로 볼 값이 없는 것만 여기서 본다. 동작과 문구는 `ReviewCardTodaySentenceTests`, `HighlightEditPageTests`.
@Suite
struct TodaySentenceSourceTests {
    /// `.dsBottomBar { }`와 `.dsBottomBar(animating:) { }` 꾸밈.
    static let bottomBarModifier = #"\.dsBottomBar\s*[({]"#

    @Test(
        "V4 ReviewCardView(주석 뺌) → .dsBottomBar 0번 / 대조군: 같은 셈이 아래 바 표본은 찾고 주석 속 이름은 안 셈"
    )
    func reviewCardHasNoBottomCloseButton() throws {
        let review = try Self.screen("ReviewCard/ReviewCardView.swift")

        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: review) == 0)

        // 대조군: 아래 바 표본은 센다. 주석은 세지 않는다.
        let bottom = """
            .dsBottomBar {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
            }
            DSEmptyState(title: title, systemImage: "trash") {
                Button(String(localized: .reviewCardDismiss)) { model.close() }
            }
            """
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: bottom) == 1)
        let commented = DSSource.code("// .dsBottomBar { Button(String(localized: .reviewCardDismiss)) }\nText(a)")
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: commented) == 0)
    }

    @Test(
        "V5 따옴표: HighlightDetailView(주석 뺌) → quoted: true 0번"
    )
    func sentenceCardsQuotedPerScreen() throws {
        let detail = try Self.screen("HighlightDetail/HighlightDetailView.swift")

        #expect(DSSource.count(of: "quoted: true", in: detail) == 0, "HighlightDetailView")
    }

    @Test(
        "V1 LibraryView(주석 뺌) → 손으로 깐 DSColor.brandTint 0번 / 대조군: 같은 셈이 손으로 깐 카드 표본의 DSColor.brandTint를 찾음"
    )
    func libraryUsesTodaySentenceCard() throws {
        let library = try Self.screen("Library/LibraryView.swift")

        #expect(DSSource.count(of: "DSColor.brandTint", in: library) == 0)

        // 대조군: 손으로 깐 면 표본은 찾는다.
        let handmade = ".background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))"
        #expect(DSSource.count(of: "DSColor.brandTint", in: handmade) == 1)
    }

    @Test(
        "V6 HighlightDetailView(주석 뺌) → highlightPageAlertTitle 0번 / 대조군: 같은 셈이 쪽수 알림창 표본을 찾음"
    )
    func pageFieldMovesIntoEditSheet() throws {
        let detail = try Self.screen("HighlightDetail/HighlightDetailView.swift")

        #expect(DSSource.count(of: "highlightPageAlertTitle", in: detail) == 0)

        // 대조군: 알림창 쪽수 입력 표본은 찾는다.
        let alert = """
            .alert(String(localized: .highlightPageAlertTitle), isPresented: $model.isPageAlertPresented) {
                TextField(String(localized: .highlightPagePlaceholder), text: $model.pageText)
                    .keyboardType(.numberPad)
            }
            """
        #expect(DSSource.count(of: "highlightPageAlertTitle", in: alert) == 1)
    }

    // MARK: - 소스 읽기

    /// `ios/Chaekmeokja/Features/` 기준 경로의 화면 소스(주석 뺌, 문자열은 둠).
    private static func screen(_ path: String) throws -> String {
        DSSource.code(try DSSource.read("Chaekmeokja/Features/" + path))
    }
}
