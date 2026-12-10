import Foundation
import Testing

/// 독서 끝 시트 중 화면 모델로 볼 수 없는 것: 닫기와 다 닫힌 뒤 일, 감상 장 없음.
/// 울림은 되짚어 보기에서 문장을 고르며 남긴다.
/// 소스 글자를 보는 판정이라 약하다(`tests.md`). 줄마다 같은 셈이 다른 파일에서는 찾는 대조군을 둔다.
@Suite
struct SummaryFeelingSourceTests {
    private static func code(_ path: String) throws -> String {
        DSSource.code(try DSSource.read(path))
    }

    private static let endSheetPath = "Chaekmeokja/Features/Summary/SessionEndSheet.swift"
    private static let summaryViewPath = "Chaekmeokja/Features/Summary/SummaryView.swift"

    @Test(
        "V14 SessionEndSheet → 닫기(dismissEndSheet) 1번 이상, 감상 장(FeelingStepView·nextFeeling·skipFeelings) 0번. 대조군: 같은 셈이 표본에서 FeelingStepView를 찾음"
    )
    func endSheetUsesPromptSheetSteps() throws {
        let sheet = try Self.code(Self.endSheetPath)

        #expect(DSSource.wordCount(of: "dismissEndSheet", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "FeelingStepView", in: sheet) == 0)
        #expect(DSSource.wordCount(of: "nextFeeling", in: sheet) == 0)
        #expect(DSSource.wordCount(of: "skipFeelings", in: sheet) == 0)

        // 대조군: 같은 셈이 이름을 찾는다.
        #expect(DSSource.wordCount(of: "FeelingStepView", in: "FeelingStepView(model: model)") == 1)
    }

    @Test(
        "V15 SummaryView → 밀어 닫으면 dismissEndSheet, 다 닫힌 뒤 onDismiss에서 endSheetDidDismiss. NotifyAskSheet 0번. 대조군: 같은 셈이 LibraryView의 onDismiss를 찾음"
    )
    func summaryViewPresentsOneEndSheet() throws {
        let view = try Self.code(Self.summaryViewPath)

        #expect(DSSource.wordCount(of: "dismissEndSheet", in: view) >= 1)
        #expect(DSSource.regexCount(of: #"onDismiss:\s*(\{\s*)?model\.endSheetDidDismiss\b"#, in: view) == 1)
        #expect(DSSource.callCount(of: "NotifyAskSheet", in: view) == 0)

        // 대조군: 다 닫힌 뒤 일을 하는 다른 화면은 같은 셈으로 찾는다.
        let library = try Self.code("Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(DSSource.regexCount(of: #"onDismiss:\s*(\{\s*)?model\.bookPickerDidDismiss\b"#, in: library) == 1)
    }
}
