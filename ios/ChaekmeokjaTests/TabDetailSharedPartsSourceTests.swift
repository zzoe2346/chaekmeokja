import Foundation
import Testing

/// 탭 화면 셋과 상세 화면 셋이 줄·아래 버튼 자리·글자를 디자인 시스템 공용 부품(SEO-202)으로 그리는지
/// 소스(주석 뺌)로 본다(SEO-203). 동작과 문구는 있던 화면 모델 테스트가 본다.
@Suite
struct TabDetailSharedPartsSourceTests {
    /// 해보기 줄이 있는 화면: 해보기 탭, 책 상세, 문장 상세.
    static let actionRowScreens = [
        "Actions/ActionListView.swift",
        "BookDetail/BookDetailView.swift",
        "HighlightDetail/HighlightDetailView.swift",
    ]

    /// 아래 버튼 자리가 있는 상세: 해보기 상세, 되짚어 보기 카드, 책 상세.
    static let bottomBarScreens = [
        "ActionDetail/ActionDetailView.swift",
        "ReviewCard/ReviewCardView.swift",
        "BookDetail/BookDetailView.swift",
    ]

    /// 이 이슈가 글자 역할로 옮기는 파일. `Library/BookAddView.swift`는 남긴다.
    static let textStyleScreens = [
        "ActionDetail/ActionDetailView.swift",
        "Actions/ActionListView.swift",
        "BookDetail/BookDetailView.swift",
        "HighlightDetail/EditFieldFooter.swift",
        "HighlightDetail/HighlightDetailView.swift",
        "Library/LibraryView.swift",
        "MySentences/MySentencesView.swift",
        "ReviewCard/ReviewCardView.swift",
    ]

    /// `.dsBottomBar { }`와 `.dsBottomBar(animating:) { }` 꾸밈.
    static let bottomBarModifier = #"\.dsBottomBar\s*[({]"#

    @Test(
        "SEO-203 V1 문장 탭·책 상세·되짚어 보기 카드의 문장 줄 → 세 파일(주석 뺌)에 SentenceRow( 1번 이상, MySentencesView에 placement: .list 0번, BookDetailView에 .sentenceStyle( 0번, ReviewCardView에 .sentenceStyle(.sentenceMuted) 0번 / 대조군: 같은 셈이 Gallery와 표본에서는 찾고 주석 속 이름은 안 셈"
    )
    func sentenceRowsUseSentenceRow() throws {
        let list = try Self.screen("MySentences/MySentencesView.swift")
        let book = try Self.screen("BookDetail/BookDetailView.swift")
        let review = try Self.screen("ReviewCard/ReviewCardView.swift")

        #expect(DSSource.callCount(of: "SentenceRow", in: list) >= 1, "MySentencesView")
        #expect(DSSource.callCount(of: "SentenceRow", in: book) >= 1, "BookDetailView")
        #expect(DSSource.callCount(of: "SentenceRow", in: review) >= 1, "ReviewCardView")
        #expect(DSSource.count(of: "placement: .list", in: list) == 0, "MySentencesView")
        #expect(DSSource.count(of: ".sentenceStyle(", in: book) == 0, "BookDetailView")
        #expect(DSSource.count(of: ".sentenceStyle(.sentenceMuted)", in: review) == 0, "ReviewCardView")

        // 대조군: 같은 셈이 부품을 쓰는 견본과 손으로 그린 줄 표본에서는 찾고, 주석 속 이름은 세지 않는다.
        let gallery = try Self.gallery()
        #expect(DSSource.callCount(of: "SentenceRow", in: gallery) >= 1)
        let listCard = "SentenceCard(text: row.text, source: row.sourceText, placement: .list, showAllTitle: nil)"
        #expect(DSSource.count(of: "placement: .list", in: listCard) == 1)
        #expect(DSSource.count(of: ".sentenceStyle(", in: "Text(title).sentenceStyle(.body)") == 1)
        let similar = "Text(similar.text)\n    .sentenceStyle(.sentenceMuted)"
        #expect(DSSource.count(of: ".sentenceStyle(.sentenceMuted)", in: similar) == 1)
        let commented = DSSource.code("// SentenceRow(text: text, source: source)\nText(text)")
        #expect(DSSource.callCount(of: "SentenceRow", in: commented) == 0)
    }

    @Test(
        "SEO-203 V2 해보기 탭·책 상세·문장 상세의 해보기 줄 → ActionListView·BookDetailView·HighlightDetailView(주석 뺌)에 DSActionRow( 1번 이상, DSCheckMark( 0번 / 대조군: 같은 셈이 DSActionRow.swift의 DSCheckMark(와 Gallery의 DSActionRow(를 찾고 ActionRow( 표본은 DSActionRow(로 안 셈"
    )
    func actionRowsUseDSActionRow() throws {
        for path in Self.actionRowScreens {
            let source = try Self.screen(path)
            #expect(DSSource.callCount(of: "DSActionRow", in: source) >= 1, "\(path)")
            #expect(DSSource.callCount(of: "DSCheckMark", in: source) == 0, "\(path)")
        }

        // 대조군: 체크를 그리는 부품과 부품을 쓰는 견본에서는 찾는다. 앞에 글자가 붙은 이름은 따로 센다.
        let component = DSSource.code(try Self.component("DSActionRow.swift"))
        #expect(DSSource.callCount(of: "DSCheckMark", in: component) >= 1)
        #expect(DSSource.callCount(of: "DSActionRow", in: try Self.gallery()) >= 1)
        let localRow = "ActionRow(row: row, onOpen: { open(row) }, onToggle: { toggle(row) })"
        #expect(DSSource.callCount(of: "DSActionRow", in: localRow) == 0)
        #expect(DSSource.callCount(of: "DSCheckMark", in: "DSCheckMark(isOn: row.isDone, font: nil)") == 1)
    }

    @Test(
        "SEO-203 V3 상세의 아래 버튼 자리 → ActionDetailView·ReviewCardView·BookDetailView(주석 뺌)에 .dsBottomBar 꾸밈 1번 이상, safeAreaBar( 0번, safeAreaInset(edge: .bottom 0번 / 대조군: 같은 셈이 DSBottomBar.swift의 safeAreaBar(와 표본의 .dsBottomBar(animating:)·safeAreaInset을 찾음"
    )
    func detailBottomBarsUseDSBottomBar() throws {
        for path in Self.bottomBarScreens {
            let source = try Self.screen(path)
            #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: source) >= 1, "\(path)")
            #expect(DSSource.count(of: "safeAreaBar(", in: source) == 0, "\(path)")
            #expect(DSSource.count(of: "safeAreaInset(edge: .bottom", in: source) == 0, "\(path)")
        }

        // 대조군: 바를 까는 부품에서는 safeAreaBar(를 찾고, 꾸밈 두 꼴과 손으로 깐 바 표본도 찾는다.
        let bar = DSSource.code(try Self.component("DSBottomBar.swift"))
        #expect(DSSource.count(of: "safeAreaBar(", in: bar) >= 1)
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: "loaded\n    .dsBottomBar { buttons }") == 1)
        let animating = ".dsBottomBar(animating: model.error) { buttons }"
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: animating) == 1)
        #expect(DSSource.regexCount(of: Self.bottomBarModifier, in: "DSBottomBar { buttons }") == 0)
        let inset = "loaded.safeAreaInset(edge: .bottom) { startReadingBar }"
        #expect(DSSource.count(of: "safeAreaInset(edge: .bottom", in: inset) == 1)
    }

    @Test(
        "SEO-203 V4 맡은 8개 파일(BookAddView 빼고) → 각각(주석 뺌) .font(. 0번, .dsTextStyle( 1번 이상 / 대조군: 같은 셈이 DSTextStyle.swift의 .font(.와 SentenceRow.swift의 .dsTextStyle(를 찾음, 목록에 BookAddView 없음"
    )
    func ownedScreensUseTextStyles() throws {
        #expect(Self.textStyleScreens.count == 8)
        #expect(!Self.textStyleScreens.contains("Library/BookAddView.swift"))
        for path in Self.textStyleScreens {
            let source = try Self.screen(path)
            #expect(DSSource.count(of: ".font(.", in: source) == 0, "\(path)")
            #expect(DSSource.callCount(of: "dsTextStyle", in: source) >= 1, "\(path)")
        }

        // 대조군: 글자 역할을 정의하는 곳에서는 글꼴 지정을, 역할을 쓰는 부품에서는 역할 호출을 찾는다.
        let textStyle = DSSource.code(
            try DSSource.read("Packages/DesignSystem/Sources/DesignSystem/Tokens/DSTextStyle.swift"))
        #expect(DSSource.count(of: ".font(.", in: textStyle) >= 1)
        let sentenceRow = DSSource.code(try Self.component("SentenceRow.swift"))
        #expect(DSSource.callCount(of: "dsTextStyle", in: sentenceRow) >= 1)
    }

    // MARK: - 소스 읽기

    /// `ios/Chaekmeokja/Features/` 기준 경로의 화면 소스(주석 뺌, 문자열은 둠).
    private static func screen(_ path: String) throws -> String {
        DSSource.code(try DSSource.read("Chaekmeokja/Features/" + path))
    }

    /// DesignSystem `Components/`의 파일 하나(주석 그대로).
    private static func component(_ name: String) throws -> String {
        try String(contentsOf: DSSource.componentsURL.appendingPathComponent(name), encoding: .utf8)
    }

    /// 부품 견본(주석 뺌).
    private static func gallery() throws -> String {
        DSSource.code(
            try String(
                contentsOf: DSSource.galleryURL.appendingPathComponent("ComponentGallery.swift"), encoding: .utf8))
    }
}
