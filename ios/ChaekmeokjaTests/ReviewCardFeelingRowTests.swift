import Foundation
import Testing

/// 오늘의 문장 시트의 감상 칸과 연관 있는 문장 칸(SEO-252).
/// 줄을 누르면 문장 상세로 가는 동작(`editFeeling()`)은 머지된 SEO-233 V2가 보고, 여기서는 연결과 문구, 카드 자리를 본다.
@Suite
struct ReviewCardFeelingRowTests {
    @Test(
        """
        SEO-252 V25 오늘의 문장 시트 감상 칸 → FeelingSummary( 식에 title .feelingSectionTitle("내 감상"), \
        emptyTitle .reviewCardFeelingLeaveRow("이 문장에 감상 남기기"), onEdit model.editFeeling(). \
        대조군: 옛 문구 reviewCard.feeling.leave "감상 남기기"는 그대로, 옛 식은 가름
        """
    )
    func feelingRowWiring() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["reviewCard.feeling.leaveRow"] == ["이 문장에 감상 남기기"])
        #expect(catalog.koValues["feeling.section.title"] == ["내 감상"])

        let code = try SectionHeaderSource.code("ReviewCard/ReviewCardView.swift")
        let calls = MovedCopy.calls(named: "FeelingSummary", in: code)
        #expect(calls.count == 1)
        #expect(Self.missing(in: calls) == [])

        // 대조군: 옛 문구는 남고(SEO-233 V2가 봄), 옛 식은 잡는다.
        #expect(catalog.koValues["reviewCard.feeling.leave"] == ["감상 남기기"])
        let old = """
            FeelingSummary(
                title: String(localized: .reviewCardFeelingTitle),
                editTitle: String(localized: .reviewCardFeelingEdit),
                emptyTitle: String(localized: .reviewCardFeelingLeave),
                content: model.feelingSummary,
                onEdit: { model.editFeeling() }
            )
            """
        #expect(
            Self.missing(in: MovedCopy.calls(named: "FeelingSummary", in: old)) == [
                "title: String(localized: .feelingSectionTitle)",
                "emptyTitle: String(localized: .reviewCardFeelingLeaveRow)",
            ])
    }

    @Test(
        """
        SEO-252 V26 오늘의 문장 시트 연관 있는 문장 → similarSection 몸에 \
        .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg)) 1번 이상(카드 안). \
        대조군: 같은 읽기가 카드 없던 옛 모양에서는 0번
        """
    )
    func similarSitsInCard() throws {
        let code = try SectionHeaderSource.code("ReviewCard/ReviewCardView.swift")
        let body = try SectionHeaderSource.body(after: "private func similarSection(", in: code)
        #expect(DSSource.count(of: Self.card, in: body) >= 1)
        #expect(DSSource.callCount(of: "SentenceRow", in: body) >= 1)

        // 대조군
        let old = """
            private func similarSection(_ similar: ReviewCardModel.SimilarRow) -> some View {
                VStack(alignment: .leading, spacing: DSSpacing.s2) {
                    Button { model.selectSimilar() } label: {
                        SentenceRow(text: similar.text, source: similar.source, lineLimit: nil)
                    }
                }
            }
            """
        let oldBody = try SectionHeaderSource.body(after: "private func similarSection(", in: old)
        #expect(DSSource.count(of: Self.card, in: oldBody) == 0)
        #expect(DSSource.callCount(of: "SentenceRow", in: oldBody) == 1)
    }

    private static let card = ".background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))"

    private static let wanted = [
        "title: String(localized: .feelingSectionTitle)",
        "emptyTitle: String(localized: .reviewCardFeelingLeaveRow)",
        "model.editFeeling()",
    ]

    /// 감상 칸 식에 빠진 연결.
    private static func missing(in calls: [String]) -> [String] {
        wanted.filter { part in !calls.contains { $0.contains(part) } }
    }
}
