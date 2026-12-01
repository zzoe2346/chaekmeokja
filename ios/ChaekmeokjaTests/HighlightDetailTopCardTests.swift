import Foundation
import Testing

/// 문장 상세 맨 위가 문장과 출처·날짜를 담은 카드 하나인지(SEO-252). `HighlightDetailView.swift` 소스(주석 뺌)로 본다.
/// 출처·날짜 값(`sourceLine`, `dateLine`)은 화면 모델 테스트가 본다.
@Suite
struct HighlightDetailTopCardTests {
    @Test(
        """
        SEO-252 V22 문장 상세 맨 위 → SentenceCard( 1번이고 source: model.sourceLine·timeText: model.dateLine, \
        bookLine 0번, 사진 줄(photoRow·openPhoto)은 그 카드의 Section 안에만, model.sourceLine 1번. \
        대조군: 같은 읽기가 옛 모양(source: nil, 출처만 담은 둘째 Section)을 가름
        """
    )
    func topIsOneCard() throws {
        let code = try SectionHeaderSource.code("HighlightDetail/HighlightDetailView.swift")
        #expect(Self.problems(in: code) == [])

        // 대조군: 출처·날짜를 카드 밖 둘째 Section의 bookLine에 그리던 모양.
        #expect(
            Self.problems(in: Self.oldShape) == [
                "source: model.sourceLine 없음", "timeText: model.dateLine 없음", "bookLine 1번",
                "사진 줄이 카드 밖 Section에", "model.sourceLine 0번",
            ])
        #expect(Self.problems(in: Self.newShape) == [])
    }

    /// 맨 위가 카드 하나가 아닌 까닭들. 비면 카드 하나다.
    private static func problems(in code: String) -> [String] {
        var found: [String] = []
        let cards = MovedCopy.calls(named: "SentenceCard", in: code)
        if cards.count != 1 { found.append("SentenceCard \(cards.count)번") }
        if !cards.contains(where: { $0.contains("source: model.sourceLine") }) {
            found.append("source: model.sourceLine 없음")
        }
        if !cards.contains(where: { $0.contains("timeText: model.dateLine") }) {
            found.append("timeText: model.dateLine 없음")
        }
        let bookLines = DSSource.wordCount(of: "bookLine", in: code)
        if bookLines > 0 { found.append("bookLine \(bookLines)번") }
        let sections = sectionExpressions(in: code)
        let photoSections = sections.filter { $0.contains("photoRow") || $0.contains("model.openPhoto()") }
        if photoSections.contains(where: { !$0.contains("SentenceCard(") }) { found.append("사진 줄이 카드 밖 Section에") }
        let sourceLines = DSSource.wordCount(of: "model.sourceLine", in: code)
        if sourceLines != 1 { found.append("model.sourceLine \(sourceLines)번") }
        return found
    }

    /// `Section {`, `Section(…)` 식마다 그 식 끝까지.
    private static func sectionExpressions(in code: String) -> [String] {
        (MovedCopy.standaloneRanges(of: "Section {", in: code) + MovedCopy.standaloneRanges(of: "Section(", in: code))
            .map { MovedCopy.viewExpression(from: $0.lowerBound, in: code) }
    }

    private static let oldShape = """
        if let detail = model.detail {
            Section {
                SentenceCard(
                    text: detail.text, source: nil, timeText: "", placement: .standalone, showAllTitle: nil,
                    quoted: false
                )
            }
            Section {
                Button {
                    Task { await model.openPhoto() }
                } label: {
                    bookLine
                }
            }
        }
        """

    private static let newShape = """
        if let detail = model.detail {
            Section {
                SentenceCard(
                    text: detail.text, source: model.sourceLine, timeText: model.dateLine ?? "",
                    placement: .standalone, showAllTitle: nil, quoted: false
                )
                if model.hasPhoto { photoRow }
            }
        }
        """
}
