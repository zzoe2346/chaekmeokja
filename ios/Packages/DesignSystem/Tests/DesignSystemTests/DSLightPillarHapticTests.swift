import DesignSystem
import Testing

/// 빛 기둥을 끄는 동안 단계가 바뀔 때의 진동 세기(SEO-284). 시제품 값: 세기 min(1, 0.45 + 0.11×단계).
@Suite
struct DSLightPillarHapticTests {
    @Test(
        "SEO-284 V5 단계 5개에서 단계별 진동 → 1은 light 0.56, 2는 medium 0.67, 3은 medium 0.78, 4는 heavy 0.89, 5는 heavy 1.0. 대조군: 단계가 오를수록 세기가 커지고 무게가 줄지 않으며, 1과 5는 다르다"
    )
    func hapticGrowsWithLevel() {
        let expected: [(level: Int, weight: DSLightPillar.Haptic.Weight, intensity: Double)] = [
            (1, .light, 0.56),
            (2, .medium, 0.67),
            (3, .medium, 0.78),
            (4, .heavy, 0.89),
            (5, .heavy, 1.0),
        ]
        for row in expected {
            let haptic = DSLightPillar.haptic(forLevel: row.level, count: 5)
            #expect(haptic.weight == row.weight, "단계 \(row.level)")
            #expect(abs(haptic.intensity - row.intensity) < 0.001, "단계 \(row.level)")
        }

        // 대조군: 낮은 단계는 약하고 높을수록 세다.
        let haptics = (1...5).map { DSLightPillar.haptic(forLevel: $0, count: 5) }
        for (lower, higher) in zip(haptics, haptics.dropFirst()) {
            #expect(lower.intensity < higher.intensity)
            #expect(lower.weight <= higher.weight)
        }
        #expect(haptics[0] != haptics[4])
        #expect(DSLightPillar.Haptic.Weight.light < DSLightPillar.Haptic.Weight.heavy)
    }
}
