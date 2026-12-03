import DesignSystem
import SwiftUI
import Testing

@testable import Chaekmeokja

/// 인생문장 순간 카드(SEO-277)의 금색 토큰, 문구, 동작 줄이기.
@MainActor
@Suite
struct LifeMomentViewTests {
    @Test(
        "SEO-277 V6 인생문장 카드 → 테두리 LifeMomentView.border == DSColor.lifeGoldLine, 제목 색 titleColor == DSColor.lifeGold. 대조군: 테두리 != DSColor.lifeGold·DSColor.brand, 제목 색 != DSColor.lifeGoldLine·DSColor.ink"
    )
    func usesLifeGoldTokens() {
        #expect(LifeMomentView.border == DSColor.lifeGoldLine)
        #expect(LifeMomentView.titleColor == DSColor.lifeGold)

        // 대조군: 같은 비교가 두 금색 토큰과 다른 토큰을 구별한다.
        #expect(LifeMomentView.border != DSColor.lifeGold)
        #expect(LifeMomentView.border != DSColor.brand)
        #expect(LifeMomentView.titleColor != DSColor.lifeGoldLine)
        #expect(LifeMomentView.titleColor != DSColor.ink)
    }

    @Test(
        "SEO-277 V7 동작 줄이기 켬 → LifeMomentView.resolved(reduceMotion: true) == .fade(흐려짐). 대조군: 끔 → .flip(뒤집기·조각)"
    )
    func reduceMotionFades() {
        #expect(LifeMomentView.resolved(reduceMotion: true) == .fade)
        #expect(LifeMomentView.resolved(reduceMotion: false) == .flip)
    }

    @Test("SEO-277 V8 인생문장 순간 문구 → 제목 \"인생문장\", 버튼 \"감정 고르기\"")
    func copy() {
        #expect(LifeMomentView.title == "인생문장")
        #expect(LifeMomentView.chooseEmotionTitle == "감정 고르기")
    }
}
