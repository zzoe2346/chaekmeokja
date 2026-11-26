import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 문구를 카탈로그로 옮긴 뒤(SEO-161) 지운 옛 소스 테스트 2개(LIB-03 V14, REV-14 V12)의 판정을 다시 본다.
/// 동작은 화면 모델로, 문구는 생성 심볼과 카탈로그 ko 값으로.
@Suite
@MainActor
struct CopyMovedSheetTests {
    @Test(
        "SEO-161 V65 (LIB-03 V14) 빈 시트 → isDirty false / 제목 \"  \" → false / 제목 \"a\" → true / 제목 빈 채 저자 \"b\" → true / BookAddView의 버릴까요 알림 제목이 .libraryBookAddDiscardTitle(\"적은 내용을 버릴까요?\") 1번, interactiveDismissDisabled(model.isDirty) 1번"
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
        #expect(MovedCopy.count(of: "String(localized: .libraryBookAddDiscardTitle)", in: view) == 1)
        #expect(MovedCopy.shownCount(of: "적은 내용을 버릴까요?", in: view, symbols: symbols) == 1)
        #expect(MovedCopy.count(of: "interactiveDismissDisabled(model.isDirty)", in: view) == 1)

        // 대조군: 그 문구를 쓰지 않는 화면(ReviewView)에서는 0번으로 센다.
        let review = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")
        #expect(MovedCopy.shownCount(of: "적은 내용을 버릴까요?", in: review, symbols: symbols) == 0)
    }

    @Test(
        "SEO-161 V66 (REV-14 V12) ReviewView의 그 자리 펼침 → .reviewOtherSentences(\"이 페이지의 다른 문장 %lld개 더 보기\") 1번, \"더\" 없는 \"개 보기\" 문구 0번, 펼친 뒤 .reviewCollapse(\"접기\") 1번. 대조군: 옛 문구 \"개 보기\"는 1번으로 셈"
    )
    func reviewOtherSentencesUsesCatalogMoreAndCollapse() throws {
        let symbols = try MovedCopy.symbolValues()
        let review = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")

        #expect(symbols["reviewOtherSentences"] == ["이 페이지의 다른 문장 %lld개 더 보기"])
        #expect(MovedCopy.count(of: "String(localized: .reviewOtherSentences(", in: review) == 1)
        #expect(MovedCopy.shownCount(of: "이 페이지의 다른 문장", in: review, symbols: symbols) == 1)
        #expect(MovedCopy.shownCount(of: "개 보기", in: review, symbols: symbols) == 0)

        #expect(symbols["reviewCollapse"] == ["접기"])
        #expect(MovedCopy.count(of: "String(localized: .reviewCollapse)", in: review) == 1)
        #expect(MovedCopy.usedValues(in: review, symbols: symbols).filter { $0 == "접기" }.count == 1)

        // 대조군: 옛 문구(글자 그대로)는 "개 보기"로 잡고, 새 문구는 잡지 않는다.
        let old = "Button(\"이 페이지의 다른 문장 \\(count)개 보기\") {}"
        #expect(MovedCopy.shownCount(of: "개 보기", in: old, symbols: symbols) == 1)
        let new = "Button(String(localized: .reviewOtherSentences(count))) {}"
        #expect(MovedCopy.shownCount(of: "개 보기", in: new, symbols: symbols) == 0)
        #expect(MovedCopy.shownCount(of: "개 더 보기", in: new, symbols: symbols) == 1)
    }
}
