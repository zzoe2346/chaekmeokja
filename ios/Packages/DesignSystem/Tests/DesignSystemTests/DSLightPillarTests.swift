import DesignSystem
import SwiftUI
import Testing

/// 끌어올려 울림을 고르는 빛 기둥(SEO-274). 끄는 동안 상태는 `DSLightPillar.Tracking`으로 본다.
/// 기둥 높이 330, 단계 5개에서 각 단계 한가운데 손가락 y: 1단계 297, 2단계 231, 3단계 165, 4단계 99, 5단계 33.
@MainActor
@Suite
struct DSLightPillarTests {
    private static let levels = [
        DSLevelSlider.Level(name: "스쳐 감", meaning: "읽고 지나감"),
        DSLevelSlider.Level(name: "머묾", meaning: "잠깐 멈춰 다시 읽음"),
        DSLevelSlider.Level(name: "스며듦", meaning: "생각이 조금 바뀜"),
        DSLevelSlider.Level(name: "새겨짐", meaning: "오래 기억하고 싶음"),
        DSLevelSlider.Level(name: "인생문장", meaning: "평생 가져갈 문장"),
    ]

    private static let copy = DSLevelSlider.Copy(unselected: "울림을 골라 주세요", accessibilityLabel: "울림")

    private static let height: CGFloat = 330

    @Test(
        "SEO-274 V1 높이 330 기둥을 아래(y 297)에서 위(y 33)로 끌면 → 단계 1·2·3·4·5로 바뀌고 바뀔 때마다 hapticCount 1씩 증가. 대조군: 같은 단계 안(y 290, 200, 10)에서 움직이면 hapticCount 그대로"
    )
    func dragUpChangesLevelWithHaptic() {
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        #expect(tracking.level == nil)
        #expect(tracking.progress == 0)
        #expect(!tracking.isDragging)

        tracking.drag(toY: 297, height: Self.height)
        #expect(tracking.isDragging)
        #expect(tracking.level == 1)
        let base = tracking.hapticCount

        // 대조군: 같은 1단계 안
        tracking.drag(toY: 290, height: Self.height)
        #expect(tracking.level == 1)
        #expect(tracking.hapticCount == base)

        tracking.drag(toY: 231, height: Self.height)
        #expect(tracking.level == 2)
        #expect(tracking.hapticCount == base + 1)

        // 대조군: 같은 2단계 안
        tracking.drag(toY: 200, height: Self.height)
        #expect(tracking.level == 2)
        #expect(tracking.hapticCount == base + 1)

        tracking.drag(toY: 165, height: Self.height)
        #expect(tracking.level == 3)
        #expect(tracking.hapticCount == base + 2)
        // 끄는 동안 채움은 손가락 높이를 따른다.
        #expect(Self.isClose(tracking.progress, 0.5))

        tracking.drag(toY: 99, height: Self.height)
        #expect(tracking.level == 4)
        #expect(tracking.hapticCount == base + 3)

        tracking.drag(toY: 33, height: Self.height)
        #expect(tracking.level == 5)
        #expect(tracking.hapticCount == base + 4)

        // 대조군: 같은 5단계 안
        tracking.drag(toY: 10, height: Self.height)
        #expect(tracking.level == 5)
        #expect(tracking.hapticCount == base + 4)
        #expect(tracking.isDragging)
    }

    @Test(
        "SEO-274 V2 위(y 33, 5단계)까지 끈 뒤 아래로 y 99·165·231·297로 끌면 → 단계 4·3·2·1로 내려가고 hapticCount 1씩 증가. 기둥 아래 밖(y 400)은 1, 위 밖(y -30)은 5"
    )
    func dragDownLowersLevel() {
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        tracking.drag(toY: 33, height: Self.height)
        #expect(tracking.level == 5)
        let base = tracking.hapticCount

        tracking.drag(toY: 99, height: Self.height)
        #expect(tracking.level == 4)
        #expect(tracking.hapticCount == base + 1)

        tracking.drag(toY: 165, height: Self.height)
        #expect(tracking.level == 3)
        #expect(tracking.hapticCount == base + 2)

        tracking.drag(toY: 231, height: Self.height)
        #expect(tracking.level == 2)
        #expect(tracking.hapticCount == base + 3)

        tracking.drag(toY: 297, height: Self.height)
        #expect(tracking.level == 1)
        #expect(tracking.hapticCount == base + 4)

        // 기둥 아래 밖은 1단계에 머문다(바뀌지 않으니 햅틱 없음).
        tracking.drag(toY: 400, height: Self.height)
        #expect(tracking.level == 1)
        #expect(tracking.hapticCount == base + 4)

        // 기둥 위 밖은 5단계.
        tracking.drag(toY: -30, height: Self.height)
        #expect(tracking.level == 5)
        #expect(tracking.hapticCount == base + 5)
    }

    @Test(
        "SEO-274 V3 selection 2에서 y 140(3단계, 채움 약 0.576)으로 끌고 놓으면 → Release(before 2, after 3), selection 3, 채움 0.6, isDragging false. 끄는 동안 selection은 2. 대조군: 끌지 않고 놓으면 nil, selection 2 그대로"
    )
    func releaseSnapsAndReportsBeforeAfter() {
        // 대조군: 끌지 않고 놓기
        var idle = DSLightPillar.Tracking(selection: 2, count: 5)
        #expect(idle.release() == nil)
        #expect(idle.selection == 2)
        #expect(!idle.isDragging)

        var tracking = DSLightPillar.Tracking(selection: 2, count: 5)
        tracking.drag(toY: 140, height: Self.height)
        #expect(tracking.level == 3)
        #expect(Self.isClose(tracking.progress, 0.576))
        // 놓기 전에는 바인딩에 쓸 값이 그대로다.
        #expect(tracking.selection == 2)

        let release = tracking.release()
        #expect(release == DSLightPillar.Release(before: 2, after: 3))
        #expect(tracking.selection == 3)
        #expect(tracking.level == 3)
        #expect(Self.isClose(tracking.progress, 0.6))
        #expect(!tracking.isDragging)
    }

    @Test(
        "SEO-274 V3 안 고름에서 y 33(5단계)으로 끌고 놓으면 → Release(before nil, after 5), selection 5, 채움 1. 대조군: 다시 y 297(1단계)으로 끌고 놓으면 Release(before 5, after 1), 채움 0.2"
    )
    func releaseFromUnselected() {
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        tracking.drag(toY: 33, height: Self.height)
        #expect(tracking.selection == nil)

        #expect(tracking.release() == DSLightPillar.Release(before: nil, after: 5))
        #expect(tracking.selection == 5)
        #expect(Self.isClose(tracking.progress, 1))

        tracking.drag(toY: 297, height: Self.height)
        #expect(tracking.release() == DSLightPillar.Release(before: 5, after: 1))
        #expect(tracking.selection == 1)
        #expect(tracking.level == 1)
        #expect(Self.isClose(tracking.progress, 0.2))
    }

    @Test(
        "SEO-274 V7 끌고 놓은 뒤 다시 끌지 않고 한 번 더 놓으면 → nil, selection 그대로. 대조군: 첫 놓기는 Release(before nil, after 4)"
    )
    func secondReleaseWithoutDragIsNil() {
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        tracking.drag(toY: 99, height: Self.height)
        #expect(tracking.release() == DSLightPillar.Release(before: nil, after: 4))
        #expect(tracking.release() == nil)
        #expect(tracking.selection == 4)
        #expect(!tracking.isDragging)
    }

    @Test(
        "SEO-274 V4 VoiceOver 조절: 안 고름에서 +1 다섯 번 → 1·2·3·4·5, 매번 Release·hapticCount +1, 값은 스쳐 감…인생문장. 5에서 +1 → nil, 그대로. -1 → 4(새겨짐). 대조군: 안 고름에서 -1 → 1, 1에서 -1 → nil"
    )
    func accessibilityAdjustStepsByOne() {
        var tracking = DSLightPillar.Tracking(selection: nil, count: 5)
        #expect(tracking.hapticCount == 0)
        #expect(Self.value(tracking.level) == "울림을 골라 주세요")

        #expect(tracking.adjust(by: 1) == DSLightPillar.Release(before: nil, after: 1))
        #expect(tracking.selection == 1)
        #expect(tracking.level == 1)
        #expect(Self.isClose(tracking.progress, 0.2))
        #expect(tracking.hapticCount == 1)
        #expect(Self.value(tracking.level) == "스쳐 감")

        #expect(tracking.adjust(by: 1) == DSLightPillar.Release(before: 1, after: 2))
        #expect(tracking.hapticCount == 2)
        #expect(Self.value(tracking.level) == "머묾")

        #expect(tracking.adjust(by: 1) == DSLightPillar.Release(before: 2, after: 3))
        #expect(Self.isClose(tracking.progress, 0.6))
        #expect(Self.value(tracking.level) == "스며듦")

        #expect(tracking.adjust(by: 1) == DSLightPillar.Release(before: 3, after: 4))
        #expect(Self.value(tracking.level) == "새겨짐")

        #expect(tracking.adjust(by: 1) == DSLightPillar.Release(before: 4, after: 5))
        #expect(tracking.selection == 5)
        #expect(Self.isClose(tracking.progress, 1))
        #expect(tracking.hapticCount == 5)
        #expect(Self.value(tracking.level) == "인생문장")

        // 끝에서 더 올리면 바뀌지 않는다.
        #expect(tracking.adjust(by: 1) == nil)
        #expect(tracking.selection == 5)
        #expect(tracking.hapticCount == 5)

        #expect(tracking.adjust(by: -1) == DSLightPillar.Release(before: 5, after: 4))
        #expect(tracking.selection == 4)
        #expect(tracking.hapticCount == 6)
        #expect(Self.value(tracking.level) == "새겨짐")

        // 대조군: 안 고름에서 내리면 1, 1에서 더 내리면 그대로.
        var lowest = DSLightPillar.Tracking(selection: nil, count: 5)
        #expect(lowest.adjust(by: -1) == DSLightPillar.Release(before: nil, after: 1))
        #expect(lowest.selection == 1)
        #expect(lowest.adjust(by: -1) == nil)
        #expect(lowest.selection == 1)
        #expect(lowest.hapticCount == 1)
    }

    @Test(
        "SEO-274 V4 accessibilityValue → 1은 스쳐 감, 3은 스며듦, 5는 인생문장, nil은 울림을 골라 주세요. 대조군: 단계 3개 목록에서 2는 머묾"
    )
    func accessibilityValueReadsLevelName() {
        #expect(Self.value(1) == "스쳐 감")
        #expect(Self.value(3) == "스며듦")
        #expect(Self.value(5) == "인생문장")
        #expect(Self.value(nil) == "울림을 골라 주세요")

        let three = Array(Self.levels.prefix(3))
        #expect(DSLightPillar.accessibilityValue(level: 2, levels: three, copy: Self.copy) == "머묾")
    }

    @Test(
        "SEO-274 V1 progress(atY:) 높이 330 → y 0은 1, 165는 0.5, 99는 0.7, 330은 0.06, 400은 0.06, -50은 1. 기본 높이 330, 최소 채움 0.06"
    )
    func progressFromFingerY() {
        #expect(DSLightPillar.defaultHeight == 330)
        #expect(DSLightPillar.lowestProgress == 0.06)

        #expect(Self.isClose(DSLightPillar.progress(atY: 0, height: 330), 1))
        #expect(Self.isClose(DSLightPillar.progress(atY: 165, height: 330), 0.5))
        #expect(Self.isClose(DSLightPillar.progress(atY: 99, height: 330), 0.7))
        #expect(Self.isClose(DSLightPillar.progress(atY: 330, height: 330), 0.06))
        #expect(Self.isClose(DSLightPillar.progress(atY: 400, height: 330), 0.06))
        #expect(Self.isClose(DSLightPillar.progress(atY: -50, height: 330), 1))
    }

    @Test(
        "SEO-274 V1 level(forProgress:) 단계 5 → 0.06은 1, 0.19는 1, 0.21은 2, 0.5는 3, 0.79는 4, 0.81은 5, 1은 5, 0은 1. 대조군: 단계 3 → 0.3은 1, 0.5는 2, 1은 3"
    )
    func levelFromProgress() {
        #expect(DSLightPillar.level(forProgress: 0.06, count: 5) == 1)
        #expect(DSLightPillar.level(forProgress: 0.19, count: 5) == 1)
        #expect(DSLightPillar.level(forProgress: 0.21, count: 5) == 2)
        #expect(DSLightPillar.level(forProgress: 0.5, count: 5) == 3)
        #expect(DSLightPillar.level(forProgress: 0.79, count: 5) == 4)
        #expect(DSLightPillar.level(forProgress: 0.81, count: 5) == 5)
        #expect(DSLightPillar.level(forProgress: 1, count: 5) == 5)
        #expect(DSLightPillar.level(forProgress: 0, count: 5) == 1)

        #expect(DSLightPillar.level(forProgress: 0.3, count: 3) == 1)
        #expect(DSLightPillar.level(forProgress: 0.5, count: 3) == 2)
        #expect(DSLightPillar.level(forProgress: 1, count: 3) == 3)
    }

    @Test("SEO-274 V6 컴포넌트 보기에 DSLightPillar 파일 묶음이 있고 칸이 비어 있지 않다")
    func gallerySectionExists() {
        let sections = ComponentGallery.sections.filter { $0.file == "DSLightPillar" }
        #expect(!sections.isEmpty)
        #expect(sections.allSatisfy { !$0.cells.isEmpty })
    }

    // MARK: - 도우미

    private static func value(_ level: Int?) -> String {
        DSLightPillar.accessibilityValue(level: level, levels: levels, copy: copy)
    }

    private static func isClose(_ actual: Double, _ expected: Double) -> Bool {
        abs(actual - expected) < 0.001
    }
}
