import APIClient
import DesignSystem
import Foundation

/// 감상 문구. 울림 단계 이름과 뜻은 카탈로그(`feeling.*`)에 둔다.
enum FeelingCopy {
    /// 울림 다섯 단계. 1(스쳐 감)부터 5(인생문장)까지.
    static var levels: [DSStarRating.Level] {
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
}
