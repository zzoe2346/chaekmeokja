import APIClient
import DesignSystem
import Testing

@testable import Chaekmeokja

/// "내 감상" 칸의 울림 단계와 감정 칩 이름(SEO-207).
@Suite
@MainActor
struct FeelingCopyTests {
    @Test(
        "SEO-207 V1 울림 단계 → 5개 차례로 스쳐 감(읽고 지나감), 머묾(잠깐 멈춰 다시 읽음), 스며듦(생각이 조금 바뀜), 새겨짐(오래 기억하고 싶음), 인생문장(평생 가져갈 문장)"
    )
    func ratingLevels() {
        let levels = FeelingCopy.levels

        #expect(levels.count == 5)
        #expect(levels.map(\.name) == ["스쳐 감", "머묾", "스며듦", "새겨짐", "인생문장"])
        #expect(
            levels.map(\.meaning) == [
                "읽고 지나감", "잠깐 멈춰 다시 읽음", "생각이 조금 바뀜", "오래 기억하고 싶음", "평생 가져갈 문장",
            ])
        #expect(levels[0] == DSStarRating.Level(name: "스쳐 감", meaning: "읽고 지나감"))
        #expect(levels[4] == DSStarRating.Level(name: "인생문장", meaning: "평생 가져갈 문장"))
    }

}
