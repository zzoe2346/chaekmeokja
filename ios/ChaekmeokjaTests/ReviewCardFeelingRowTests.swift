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
        let calls = MovedCopy.calls(named: "HighlightDetailView", in: code)
        #expect(calls.count == 1)
        #expect(calls.first?.contains("presentation: .today(title: model.header)") == true, "\(calls)")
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
        #expect(MovedCopy.calls(named: "HighlightDetailView", in: old).isEmpty)
    }

    @Test(
        "SEO-252 V26 문장 상세의 연관 있는 문장 → 카드 안 DSCardTitle( 1번 이상과 SentenceRow( 1번 이상이라 오늘의 문장 시트도 같은 카드. 대조군: 같은 셈이 카드 제목 없는 표본에서 DSCardTitle( 0번"
    )
    func similarSitsInCard() throws {
        let detail = try SectionHeaderSource.code("HighlightDetail/HighlightDetailView.swift")
        #expect(DSSource.callCount(of: "DSCardTitle", in: detail) >= 1)
        #expect(DSSource.callCount(of: "SentenceRow", in: detail) >= 1)

        // 대조군
        let old = """
            VStack(alignment: .leading, spacing: DSSpacing.s2) {
                Button { model.selectSimilar() } label: {
                    SentenceRow(text: similar.text, source: similar.source, lineLimit: nil)
                }
            }
            """
        #expect(DSSource.callCount(of: "DSCardTitle", in: old) == 0)
        #expect(DSSource.callCount(of: "SentenceRow", in: old) == 1)
    }
}
