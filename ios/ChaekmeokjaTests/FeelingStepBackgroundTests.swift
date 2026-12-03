import DesignSystem
import Foundation
import SwiftUI
import Testing
import UIKit

@testable import Chaekmeokja

/// 울림 장(SEO-275)만 검은 바탕이고, 독서 중·되짚어 보기는 `DSColor.bg` 그대로인지.
@MainActor
@Suite
struct FeelingStepBackgroundTests {
    private struct RGBA: Equatable {
        let red: Int
        let green: Int
        let blue: Int
        let alpha: Int
    }

    /// 화면 모드로 풀어 0...255로.
    private static func rgba(_ color: Color, _ style: UIUserInterfaceStyle) -> RGBA {
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
            .getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let channel = { (value: CGFloat) in Int((value * 255).rounded()) }
        return RGBA(red: channel(red), green: channel(green), blue: channel(blue), alpha: channel(alpha))
    }

    private static let black = RGBA(red: 0, green: 0, blue: 0, alpha: 255)

    @Test(
        "SEO-275 V16 울림 장 바탕 → FeelingStepView.background == DSColor.night, DSColor.night는 라이트·다크 모두 검정(0,0,0,1), 색 모드 .dark. 대조군: DSColor.bg는 라이트에서 검정이 아님"
    )
    func feelingStepIsNight() {
        #expect(FeelingStepView.background == DSColor.night)
        #expect(Self.rgba(DSColor.night, .light) == Self.black)
        #expect(Self.rgba(DSColor.night, .dark) == Self.black)
        #expect(Self.rgba(FeelingStepView.background, .light) == Self.black)
        #expect(FeelingStepView.colorScheme == .dark)

        // 대조군: 같은 셈이 앱 바탕을 검정과 구별한다.
        #expect(Self.rgba(DSColor.bg, .light) != Self.black)
    }

    @Test(
        "SEO-275 V17 독서 중(ReadingView)·되짚어 보기(ReviewView) 소스 → .background(DSColor.bg) 1번 이상, DSColor.night 0번. 대조군: 같은 셈이 FeelingStepView에서 DSColor.night를 찾음"
    )
    func readingAndReviewKeepAppBackground() throws {
        for path in [
            "Chaekmeokja/Features/Reading/ReadingView.swift", "Chaekmeokja/Features/Review/ReviewView.swift",
        ] {
            let code = DSSource.code(try DSSource.read(path))
            #expect(DSSource.count(of: ".background(DSColor.bg)", in: code) >= 1, "\(path)")
            #expect(DSSource.count(of: "DSColor.night", in: code) == 0, "\(path)")
        }

        let step = DSSource.code(try DSSource.read("Chaekmeokja/Features/Feeling/FeelingStepView.swift"))
        #expect(DSSource.count(of: "DSColor.night", in: step) >= 1)
    }
}
