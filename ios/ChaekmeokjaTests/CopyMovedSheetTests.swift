import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 책 추가 시트의 버리기와 되짚어 보기의 다른 문장 펼침(LIB-03 V14, REV-14 V12).
/// 동작은 화면 모델로, 문구는 생성 심볼의 카탈로그 ko 값으로 본다.
@Suite
@MainActor
struct CopyMovedSheetTests {
    @Test(
        "V65 (LIB-03 V14) 빈 시트 → isDirty false / 제목 \"  \" → false / 제목 \"a\" → true / 제목 빈 채 저자 \"b\" → true / 심볼 libraryBookAddDiscardTitle 값 \"적은 내용을 버릴까요?\", BookAddView에 interactiveDismissDisabled(model.isDirty) 있음"
    )
    func bookAddDiscardUsesCatalogTitle() throws {
        let sheet = BookAddModel(
            bookAddAPI: FakeBookAddAPI(.success(BookAddFixtures.book)),
            titleMaxLength: nil,
            authorMaxLength: nil
        )

        #expect(sheet.isDirty == false)

        sheet.title = "  "
        #expect(sheet.isDirty == false)

        sheet.title = "a"
        #expect(sheet.isDirty == true)

        sheet.title = ""
        sheet.author = "b"
        #expect(sheet.isDirty == true)

        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code("Chaekmeokja/Features/Library/BookAddView.swift")
        #expect(symbols["libraryBookAddDiscardTitle"] == ["적은 내용을 버릴까요?"])
        #expect(MovedCopy.count(of: "interactiveDismissDisabled(model.isDirty)", in: view) >= 1)
    }

    @Test(
        "V66 (REV-14 V12) ReviewView의 그 자리 펼침 → 심볼 reviewOtherSentences 값 \"이 페이지의 다른 문장 %lld개 더 보기\", \"더\" 없는 \"개 보기\" 문구 0번, 심볼 reviewCollapse 값 \"접기\". 대조군: 옛 문구 \"개 보기\"는 1번으로 셈"
    )
    func reviewOtherSentencesUsesCatalogMoreAndCollapse() throws {
        let symbols = try MovedCopy.symbolValues()
        let review = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")

        #expect(symbols["reviewOtherSentences"] == ["이 페이지의 다른 문장 %lld개 더 보기"])
        #expect(MovedCopy.shownCount(of: "개 보기", in: review, symbols: symbols) == 0)

        #expect(symbols["reviewCollapse"] == ["접기"])

        // 대조군: 옛 문구(글자 그대로)는 "개 보기"로 잡고, 새 문구는 잡지 않는다.
        let old = "Button(\"이 페이지의 다른 문장 \\(count)개 보기\") {}"
        #expect(MovedCopy.shownCount(of: "개 보기", in: old, symbols: symbols) == 1)
        let new = "Button(String(localized: .reviewOtherSentences(count))) {}"
        #expect(MovedCopy.shownCount(of: "개 보기", in: new, symbols: symbols) == 0)
        #expect(MovedCopy.shownCount(of: "개 더 보기", in: new, symbols: symbols) == 1)
    }
}
