import Foundation
import Testing

/// 감상 단계(SEO-208) 중 화면 모델로 볼 수 없는 것: 같은 부품, 시트 틀과 단계 전환, 시트 하나와 다 닫힌 뒤 닫기.
/// 소스 글자를 보는 판정이라 약하다(`tests.md`). 줄마다 같은 셈이 다른 파일에서는 찾는 대조군을 둔다.
@Suite
struct SummaryFeelingSourceTests {
    private static func code(_ path: String) throws -> String {
        DSSource.code(try DSSource.read(path))
    }

    private static let stepViewPath = "Chaekmeokja/Features/Feeling/FeelingStepView.swift"
    private static let endSheetPath = "Chaekmeokja/Features/Summary/SessionEndSheet.swift"
    private static let summaryViewPath = "Chaekmeokja/Features/Summary/SummaryView.swift"

    private static let slider = #"DSLevelSlider\(\s*levels:\s*FeelingCopy\.levels\b"#
    private static let emotionLoop = #"ForEach\(\s*editor\.emotionChoices\b"#
    private static let choiceChip = #"kind:\s*\.choice\(isOn:"#
    private static let addChip = #"kind:\s*\.add\b"#

    @Test(
        "SEO-208 V13 FeelingStepView → 문장 본문(SentenceText·sentenceStyle), DSLevelSlider(levels: FeelingCopy.levels), ForEach(editor.emotionChoices) 안 DSChip .choice, TextField, 더하기 칩 0번. 대조군: 같은 셈이 FeelingSection에서도 찾음"
    )
    func feelingStepUsesSameParts() throws {
        let step = try Self.code(Self.stepViewPath)

        #expect(
            DSSource.callCount(of: "SentenceText", in: step) + DSSource.regexCount(of: #"\.sentenceStyle\("#, in: step)
                >= 1)
        #expect(DSSource.regexCount(of: Self.slider, in: step) >= 1)
        #expect(DSSource.regexCount(of: Self.emotionLoop, in: step) >= 1)
        #expect(DSSource.callCount(of: "DSChip", in: step) >= 1)
        #expect(DSSource.regexCount(of: Self.choiceChip, in: step) >= 1)
        #expect(DSSource.callCount(of: "TextField", in: step) >= 1)
        #expect(DSSource.regexCount(of: Self.addChip, in: step) == 0)

        // 대조군: 문장 상세의 "내 감상" 칸(SEO-207)도 같은 셈으로 찾는다.
        let section = try Self.code("Chaekmeokja/Features/Feeling/FeelingSection.swift")
        #expect(DSSource.regexCount(of: Self.slider, in: section) >= 1)
        #expect(DSSource.regexCount(of: Self.emotionLoop, in: section) >= 1)
        #expect(DSSource.regexCount(of: Self.choiceChip, in: section) >= 1)
        #expect(DSSource.callCount(of: "TextField", in: section) >= 1)
        let highlight = try Self.code("Chaekmeokja/Features/HighlightDetail/HighlightDetailView.swift")
        #expect(
            DSSource.callCount(of: "SentenceText", in: highlight)
                + DSSource.regexCount(of: #"\.sentenceStyle\("#, in: highlight)
                + DSSource.callCount(of: "SentenceCard", in: highlight) >= 1)
    }

    @Test(
        "SEO-208 V14 SessionEndSheet → DSPromptSheet(close:step:)에 endStepIndex·endStepCount, 단계 사이 DSTransition.page(forward: true), FeelingStepView·NotifyAskBody·NotifyAskBar, 다음·건너뛰기·닫기. 대조군: 같은 셈이 ComponentGallery·NotifyAskSheet·DSToast에서 찾음"
    )
    func endSheetUsesPromptSheetSteps() throws {
        let sheet = try Self.code(Self.endSheetPath)

        #expect(DSSource.regexCount(of: #"DSPromptSheet\(\s*close:"#, in: sheet) >= 1)
        #expect(DSSource.regexCount(of: #"\bstep:"#, in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "endStepIndex", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "endStepCount", in: sheet) >= 1)
        #expect(DSSource.regexCount(of: #"\.transition\(DSTransition\.page\(forward:\s*true\)\)"#, in: sheet) >= 1)
        #expect(DSSource.callCount(of: "FeelingStepView", in: sheet) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBody", in: sheet) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBar", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "nextFeeling", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "skipFeelings", in: sheet) >= 1)
        #expect(DSSource.wordCount(of: "dismissEndSheet", in: sheet) >= 1)

        // 대조군: 컴포넌트 보기의 묻는 시트는 같은 셈으로 닫기와 단계를 찾는다.
        let gallery = try Self.code("Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift")
        #expect(DSSource.regexCount(of: #"DSPromptSheet\(\s*close:"#, in: gallery) >= 1)
        #expect(DSSource.regexCount(of: #"\bstep:"#, in: gallery) >= 1)
        // 대조군: 알림 묻기 본문과 바는 같은 셈으로 찾는다.
        let notify = try Self.code("Chaekmeokja/Features/Summary/NotifyAskSheet.swift")
        #expect(DSSource.callCount(of: "NotifyAskBody", in: notify) >= 1)
        #expect(DSSource.callCount(of: "NotifyAskBar", in: notify) >= 1)
        let toast = try Self.code("Packages/DesignSystem/Sources/DesignSystem/Components/DSToast.swift")
        #expect(DSSource.regexCount(of: #"\.transition\(DSTransition\.\w+"#, in: toast) >= 1)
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
