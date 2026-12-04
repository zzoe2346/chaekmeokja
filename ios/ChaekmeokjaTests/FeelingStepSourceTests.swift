import Foundation
import Testing

/// 울림 장 화면(SEO-275) 중 화면 모델로 볼 수 없는 것: 빛 기둥, 칸 소제목과 슬라이더가 없음, 한 줄 감상 입력 한 곳, 칩 누름 한 곳, 어두운 색 모드.
/// 소스 글자를 보는 판정이라 약하다(`tests.md`). 같은 셈이 다른 파일에서는 찾는 대조군을 둔다.
@Suite
struct FeelingStepSourceTests {
    private static func code(_ path: String) throws -> String {
        DSSource.code(try DSSource.read(path))
    }

    private static let stepViewPath = "Chaekmeokja/Features/Feeling/FeelingStepView.swift"
    private static let sectionPath = "Chaekmeokja/Features/Feeling/FeelingSection.swift"

    private static let pillar = #"DSLightPillar\(\s*levels:"#
    private static let darkScheme = #"\.environment\(\s*\\\.colorScheme,\s*(Self\.colorScheme|\.dark)\s*\)"#

    @Test(
        "SEO-275 V18 FeelingStepView → DSLightPillar(levels:) 1번 이상, .environment(\\.colorScheme, …) 어두운 모드, model.toggleEmotion( 1번, TextField 1번 이상(한 줄 감상), .sectionTitle·DSLevelSlider 0번. 대조군: 같은 셈이 FeelingSection에서 .sectionTitle·TextField·DSLevelSlider를 찾음"
    )
    func feelingStepUsesPillarWithoutSubtitles() throws {
        let step = try Self.code(Self.stepViewPath)

        #expect(DSSource.regexCount(of: Self.pillar, in: step) >= 1)
        #expect(DSSource.regexCount(of: Self.darkScheme, in: step) >= 1)
        #expect(DSSource.count(of: "model.toggleEmotion(", in: step) == 1)
        #expect(DSSource.count(of: ".dsTextStyle(.sectionTitle)", in: step) == 0)
        #expect(DSSource.callCount(of: "TextField", in: step) >= 1)
        #expect(DSSource.callCount(of: "DSLevelSlider", in: step) == 0)

        // 대조군: 문장 상세 "내 감상" 칸은 칸 이름과 한 줄 감상, 슬라이더를 그대로 둔다.
        let section = try Self.code(Self.sectionPath)
        #expect(DSSource.count(of: ".dsTextStyle(.sectionTitle)", in: section) >= 1)
        #expect(DSSource.callCount(of: "TextField", in: section) >= 1)
        #expect(DSSource.callCount(of: "DSLevelSlider", in: section) >= 1)
        #expect(DSSource.regexCount(of: Self.darkScheme, in: ".environment(\\.colorScheme, .dark)") == 1)
    }
}
