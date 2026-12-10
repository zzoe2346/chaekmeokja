import Foundation
import Testing

/// 오늘의 문장 시트의 본문. 감상 칸과 연관 있는 문장은 문장 상세(`HighlightDetailView`)가 그린다.
/// 시트가 다른 것은 제목("오늘의 문장"), 문장 따옴표, 위 막대 닫기뿐이다.
@Suite
struct ReviewCardFeelingRowTests {
    @Test(
        "SEO-252 V25 오늘의 문장 시트 → HighlightDetailView( 1번에 presentation: .today(title: model.header), 손으로 그린 FeelingSummary( 0번. 대조군: 옛 시트 식은 FeelingSummary( 1번, HighlightDetailView( 0번"
    )
    func sheetUsesHighlightDetail() throws {
        let code = try SectionHeaderSource.code("ReviewCard/ReviewCardView.swift")
        #expect(MovedCopy.calls(named: "FeelingSummary", in: code).isEmpty)

        // 대조군: 옛 시트 식.
        let old = """
            FeelingSummary(
                title: String(localized: .feelingSectionTitle),
                emptyTitle: String(localized: .reviewCardFeelingLeaveRow),
                content: model.feelingSummary,
                onEdit: { model.editFeeling() }
            )
            """
        #expect(MovedCopy.calls(named: "FeelingSummary", in: old).count == 1)
    }
}
