import DesignSystem
import Foundation
import SwiftUI
import Testing

/// 울림 장의 튀는 곡선, 흐르는 바탕, 칩이 하나씩 튀어 오르는 늦춤(SEO-284). 동작 줄이기 처리도 본다.
@Suite
struct DSMotionLiveEffectsTests {
    @Test(
        "SEO-284 V7 튀는 곡선 DSMotion.pop → 동작 줄이기(reduceMotion: true)에서 DSMotion.fade로 바뀜. 대조군: reduceMotion: false면 fade가 아님"
    )
    func popResolvesToFadeWhenReduced() {
        #expect(DSMotion.resolved(DSMotion.pop, reduceMotion: true) == DSMotion.fade)
        #expect(DSMotion.resolved(DSMotion.pop, reduceMotion: false) != DSMotion.fade)
    }

    @Test(
        "SEO-284 V6 흐르는 바탕 DSMotion.drift → 동작 줄이기면 time 0·1.3·2.5·100에서 모두 0(멈춤). 대조군: 줄이기가 아니면 time 0과 2.5의 값이 다르고, 절댓값은 driftAmplitude(0보다 큼) 이하"
    )
    func driftStopsWhenReduced() {
        let times: [TimeInterval] = [0, 1.3, 2.5, 100]
        for time in times {
            #expect(DSMotion.drift(at: time, reduceMotion: true) == 0, "time \(time)")
        }

        // 대조군: 줄이기가 아니면 시간에 따라 흐른다.
        #expect(DSMotion.driftAmplitude > 0)
        #expect(DSMotion.drift(at: 0, reduceMotion: false) != DSMotion.drift(at: 2.5, reduceMotion: false))
        for time in times {
            #expect(abs(DSMotion.drift(at: time, reduceMotion: false)) <= DSMotion.driftAmplitude, "time \(time)")
        }
    }

    @Test(
        "SEO-284 V9 칩이 하나씩 튀어 오르는 늦춤 DSMotion.popDelay → index 0은 0, index 1·2·3으로 갈수록 커짐"
    )
    func popDelayGrowsWithIndex() {
        #expect(DSMotion.popDelay(index: 0) == 0)
        #expect(DSMotion.popDelay(index: 0) < DSMotion.popDelay(index: 1))
        #expect(DSMotion.popDelay(index: 1) < DSMotion.popDelay(index: 2))
        #expect(DSMotion.popDelay(index: 2) < DSMotion.popDelay(index: 3))
    }
}
