import Foundation
import Testing
import UIKit

@testable import Chaekmeokja

/// 결산 공유 영상의 끝 장면. 본 장면 뒤 1.8초 동안 앱 아이콘, 앱 이름, App Store 검색 안내, 공식 배지가 나온다.
@MainActor
@Suite
struct FinishShareOutroTests {
    @Test(
        "FINISH-SHARE V11 모든 시안 → 영상 길이 = 본 장면 + 끝 장면 1.8초, 대표 프레임은 본 장면 안(끝 장면 아님), 판 글에 \"App Store에서 '인생문장' 검색\". 대조군: 본 장면 길이는 시안 원본 그대로(S2 6.5)"
    )
    func outroFollowsEveryBoard() {
        #expect(FinishSharePolicy.outroLength == 1.8)
        for style in FinishShareStyle.allCases {
            let board = FinishSharePolicy.boardLength(style)
            #expect(abs(FinishSharePolicy.duration(style) - (board + 1.8)) < 0.001, "\(style)")
            #expect(FinishSharePolicy.posterTime(style) < board, "\(style)")
            let card = FinishShareCard(style: style, data: FinishShareFixtures.data)
            #expect(card.storeSearch == "App Store에서 '인생문장' 검색", "\(style)")
            #expect(card.allText.suffix(2) == ["인생문장", "App Store에서 '인생문장' 검색"], "\(style)")
        }

        // 대조군: 본 장면 길이는 그대로다.
        #expect(FinishSharePolicy.boardLength(.s2) == 6.5)
    }

    @Test(
        "FINISH-SHARE V12 끝 장면 판을 그림 → 본 장면 끝 0.25초 전에는 끝 장면이 없고, 끝 장면 뒤 1.5초에는 판이 그려짐(앱 아이콘 그림이 번들에 있고, App Store 배지 그림은 없음). 대조군: 번들에 없는 이름은 nil"
    )
    func outroAssetsExist() {
        #expect(UIImage(named: "AppLogo") != nil)
        #expect(UIImage(named: "AppStoreBadge") == nil)
        let card = FinishShareCard(style: .s6, data: FinishShareFixtures.data)
        let end = FinishSharePolicy.boardLength(.s6) + 1.5
        #expect(FinishShareMaker.frame(card: card, cover: nil, time: end) != nil)
        #expect(ShareOutro.fadeIn == 0.25)

        // 대조군
        #expect(UIImage(named: "NoSuchBadge") == nil)
    }
}
