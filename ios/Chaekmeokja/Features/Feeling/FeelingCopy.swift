import APIClient
import DesignSystem
import Foundation

/// 감상 문구. 울림 단계 이름과 뜻, 감정 칩 이름은 카탈로그(`feeling.*`)에 둔다. 감정 키는 openapi enum(`FeelingEmotion`).
enum FeelingCopy {
    /// 울림 다섯 단계. 1(스쳐 감)부터 5(인생문장)까지.
    static var levels: [DSLevelSlider.Level] {
        [
            .init(
                name: String(localized: .feelingLevelGlanceName), meaning: String(localized: .feelingLevelGlanceMeaning)
            ),
            .init(
                name: String(localized: .feelingLevelLingerName), meaning: String(localized: .feelingLevelLingerMeaning)
            ),
            .init(name: String(localized: .feelingLevelSeepName), meaning: String(localized: .feelingLevelSeepMeaning)),
            .init(
                name: String(localized: .feelingLevelEngraveName),
                meaning: String(localized: .feelingLevelEngraveMeaning)),
            .init(name: String(localized: .feelingLevelLifeName), meaning: String(localized: .feelingLevelLifeMeaning)),
        ]
    }

    static var sliderCopy: DSLevelSlider.Copy {
        DSLevelSlider.Copy(
            unselected: String(localized: .feelingRatingUnselected),
            accessibilityLabel: String(localized: .feelingRatingTitle))
    }

    static func emotionTitle(_ emotion: FeelingEmotion) -> String {
        switch emotion {
        case .comfort: String(localized: .feelingEmotionComfort)
        case .insight: String(localized: .feelingEmotionInsight)
        case .empathy: String(localized: .feelingEmotionEmpathy)
        case .excitement: String(localized: .feelingEmotionExcitement)
        case .awe: String(localized: .feelingEmotionAwe)
        case .reflection: String(localized: .feelingEmotionReflection)
        case .question: String(localized: .feelingEmotionQuestion)
        case .resolve: String(localized: .feelingEmotionResolve)
        }
    }
}
