import Foundation
import Testing

/// 사용자 가이드(GuideSheet.swift)의 글자 역할과 그림 판·카드 모양을 소스(주석 줄 뺌)로 본다(SEO-234).
@Suite
struct GuideTextStyleTests {
    private static let guide = "Chaekmeokja/Features/Guide/GuideSheet.swift"
    private static let textStyle = "Packages/DesignSystem/Sources/DesignSystem/Tokens/DSTextStyle.swift"

    /// `DSColor.surface`를 바탕으로 칠한 둥근 판의 모서리 토큰 이름.
    /// `RoundedRectangle(cornerRadius: DSRadius.x)…fill(DSColor.surface)`와 `DSColor.surface, in: .rect(cornerRadius: DSRadius.x)` 꼴.
    private static let surfaceRadius = [
        #"RoundedRectangle\(cornerRadius: DSRadius\.([A-Za-z0-9]+)\)\s*\.fill\(DSColor\.surface\)"#,
        #"DSColor\.surface,\s*in:\s*(?:\.rect|RoundedRectangle)\(cornerRadius: DSRadius\.([A-Za-z0-9]+)\)"#,
    ]

    @Test(
        "SEO-234 V10 GuideSheet.swift(주석 줄 뺌) → .font(. 0번, .dsTextStyle(.note) 1번 이상, .dsTextStyle(.body) 1번 이상. 대조군: 같은 셈이 DSTextStyle.swift에서 .font(.를 찾음"
    )
    func guideUsesNoteAndBodyRoles() throws {
        let guide = try MovedCopy.code(Self.guide)

        #expect(MovedCopy.count(of: ".font(.", in: guide) == 0)
        #expect(MovedCopy.count(of: ".dsTextStyle(.note)", in: guide) >= 1)
        #expect(MovedCopy.count(of: ".dsTextStyle(.body)", in: guide) >= 1)

        // 대조군
        let textStyle = try MovedCopy.code(Self.textStyle)
        #expect(MovedCopy.count(of: ".font(.", in: textStyle) >= 1)
    }

    @Test(
        "SEO-234 V11 GuideSheet.swift 그림 판 → .frame(height: 270) 1번, DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg) 1번 / DSColor.surface 바탕 둥근 판 모서리 모두 DSRadius.md(예외: 3쪽 사진 썸네일). 대조군: 그런 판을 4개 이상 찾음"
    )
    func guideBoardAndCardShapes() throws {
        let guide = try MovedCopy.code(Self.guide)

        #expect(MovedCopy.count(of: ".frame(height: 270)", in: guide) == 1)
        #expect(
            MovedCopy.count(of: ".background(DSColor.brandTint, in: .rect(cornerRadius: DSRadius.lg))", in: guide)
                == 1)

        // 예외: 3쪽 그림의 썸네일은 찍은 사진 조각(작은 사진)이라 카드가 아니고 작은 모서리(sm)를 쓴다.
        var cards = guide
        if let thumbnail = MovedCopy.block(after: "var thumbnail: some View", in: guide) {
            cards = cards.replacingOccurrences(of: thumbnail, with: "")
        }

        var radii: [String] = []
        for pattern in Self.surfaceRadius {
            let regex = try NSRegularExpression(pattern: pattern)
            let range = NSRange(cards.startIndex..., in: cards)
            for match in regex.matches(in: cards, range: range) {
                if let name = Range(match.range(at: 1), in: cards) { radii.append(String(cards[name])) }
            }
        }
        #expect(radii.allSatisfy { $0 == "md" }, "\(radii)")

        // 대조군: 같은 읽기로 판(1쪽 쪽 판, 2쪽 쪽 판, 3쪽 문장 카드, 4쪽 문장과 갈래 카드)을 찾는다.
        #expect(radii.count >= 4, "\(radii)")
    }
}
