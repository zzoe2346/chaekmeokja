import Foundation
import Testing

/// 독서 끝 시트(SEO-208) 중 화면 모델로 볼 수 없는 것: 시트 틀과 알림 묻기, 시트 하나와 다 닫힌 뒤 닫기.
/// 감상 장은 SEO-275에서 빠졌다(울림 장 소스는 `FeelingStepSourceTests`).
/// 소스 글자를 보는 판정이라 약하다(`tests.md`). 줄마다 같은 셈이 다른 파일에서는 찾는 대조군을 둔다.
@Suite
struct SummaryFeelingSourceTests {
    private static func code(_ path: String) throws -> String {
        DSSource.code(try DSSource.read(path))
    }

    private static let endSheetPath = "Chaekmeokja/Features/Summary/SessionEndSheet.swift"
    private static let summaryViewPath = "Chaekmeokja/Features/Summary/SummaryView.swift"

    @Test(
        "SEO-208 V14 SessionEndSheet → DSPromptSheet(close:), NotifyAskBody·NotifyAskBar·닫기(dismissEndSheet), 감상 장(FeelingStepView·nextFeeling·skipFeelings) 0번(SEO-275). 대조군: 같은 셈이 ComponentGallery·NotifyAskSheet에서 찾음"
    )
    func endSheetUsesPromptSheetSteps() throws {
        let sheet = try Self.code(Self.endSheetPath)

        #expect(DSSource.regexCount(of: #"DSPromptSheet\(\s*close:"#, in: sheet) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBody", in: sheet) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBar", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "dismissEndSheet", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "FeelingStepView", in: sheet) == 0)
        #expect(DSSource.wordCount(of: "nextFeeling", in: sheet) == 0)
        #expect(DSSource.wordCount(of: "skipFeelings", in: sheet) == 0)

        // 대조군: 컴포넌트 보기의 묻는 시트는 같은 셈으로 닫기를 찾는다.
        let gallery = try Self.code("Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift")
        #expect(DSSource.regexCount(of: #"DSPromptSheet\(\s*close:"#, in: gallery) >= 1)
        // 대조군: 알림 묻기 본문과 바는 같은 셈으로 찾는다.
        let notify = try Self.code("Chaekmeokja/Features/Summary/NotifyAskSheet.swift")
        #expect(DSSource.callCount(of: "NotifyAskBody", in: notify) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBar", in: notify) >= 1)
        // 대조군: 같은 셈이 이름을 찾는다.
        #expect(DSSource.wordCount(of: "FeelingStepView", in: "FeelingStepView(model: model)") == 1)
    }

    @Test(
        "SEO-208 V15 SummaryView → 시트는 하나(.sheet 1번), isEndSheetPresented로 SessionEndSheet를 띄우고 밀어 닫으면 dismissEndSheet, 다 닫힌 뒤 onDismiss에서 endSheetDidDismiss. NotifyAskSheet 0번. 대조군: 같은 셈이 LibraryView의 onDismiss·.sheet를 찾음"
    )
    func summaryViewPresentsOneEndSheet() throws {
        let view = try Self.code(Self.summaryViewPath)

        #expect(DSSource.regexCount(of: #"\.sheet\("#, in: view) == 1)
        #expect(DSSource.wordCount(of: "isEndSheetPresented", in: view) >= 1)
        #expect(DSSource.callCount(of: "SessionEndSheet", in: view) >= 1)
        #expect(DSSource.wordCount(of: "dismissEndSheet", in: view) >= 1)
        #expect(DSSource.regexCount(of: #"onDismiss:\s*(\{\s*)?model\.endSheetDidDismiss\b"#, in: view) == 1)
        #expect(DSSource.callCount(of: "NotifyAskSheet", in: view) == 0)

        // 대조군: 다 닫힌 뒤 일을 하는 다른 화면은 같은 셈으로 찾는다.
        let library = try Self.code("Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(DSSource.regexCount(of: #"onDismiss:\s*(\{\s*)?model\.bookPickerDidDismiss\b"#, in: library) == 1)
        #expect(DSSource.regexCount(of: #"\.sheet\("#, in: library) >= 2)
    }
}
