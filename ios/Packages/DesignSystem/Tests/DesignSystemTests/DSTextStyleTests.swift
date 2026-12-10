import DesignSystem
import SwiftUI
import Testing
import UIKit

@MainActor
@Suite
struct DSTextStyleTests {
    @Test(
        "SEO-202 V14 DSTextStyle 역할 → 18개이고 brandTitle, tabTitle, coverTitle, screenTitle, sectionTitle, itemTitle, body, meta, note, number, timer와 결산 4개(WRAP-PROTO), 첫 화면 3개가 있으며 역할끼리 글꼴이 모두 다름"
    )
    func rolesAreDistinct() {
        let all = DSTextStyle.allCases
        #expect(all.count == 18, "역할 \(all.count)개")
        for role in [
            DSTextStyle.brandTitle, .tabTitle, .coverTitle, .screenTitle, .sectionTitle, .itemTitle, .body, .meta,
            .note, .number,
            .timer, .wrapTitle, .wrapBarName, .wrapHero, .wrapHeroUnit, .heroTitle, .heroEmphasis, .heroBody,
        ] {
            #expect(all.contains(role), "\(role) 역할이 없다")
        }

        var fonts: [Font] = []
        for role in all {
            #expect(!fonts.contains(role.font), "\(role) 글꼴이 다른 역할과 같다")
            fonts.append(role.font)
        }
    }

    @Test(
        "SEO-202 V15 Text에 dsTextStyle(역할)을 붙이면 → 그 역할의 font를 붙인 것과 크기가 같다. 대조군: 같은 재기로 역할끼리 크기가 다른 쌍이 있다"
    )
    func modifierAppliesRoleFont() {
        let sample = "책먹자 2026"
        var sizes: [CGSize] = []
        for role in DSTextStyle.allCases {
            let styled = measure(Text(sample).dsTextStyle(role))
            let direct = measure(Text(sample).font(role.font))
            #expect(abs(styled.width - direct.width) < 0.5, "\(role) 너비 \(styled.width), 기대 \(direct.width)")
            #expect(abs(styled.height - direct.height) < 0.5, "\(role) 높이 \(styled.height), 기대 \(direct.height)")
            sizes.append(styled)
        }

        let distinct = Set(sizes.map { "\(Int($0.width.rounded()))x\(Int($0.height.rounded()))" })
        #expect(distinct.count >= 2, "역할별 크기 \(sizes)")
    }

    private func measure(_ view: some View) -> CGSize {
        UIHostingController(rootView: view)
            .sizeThatFits(in: CGSize(width: 390, height: CGFloat.greatestFiniteMagnitude))
    }
}
