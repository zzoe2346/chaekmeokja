import Foundation

/// 칙칙함 빼기 시험 단계. Debug 빌드의 개발 도구만 바꾸고, Release는 늘 `.now`(지금 값)다.
///
/// 1. 책 색을 연하게 만들 때 RGB로 흰색을 섞지 않고 OKLCH에서 밝기만 올린다(채도 유지).
/// 2. 회색 토큰(바탕, 글자, 선)에서 초록·노랑기를 빼고 아주 약간 따뜻한 회색으로.
/// 3. 책 색의 채도에 하한을 둔다.
/// 4. 홈 히어로·쇼츠 면·오늘의 문장 카드를 책 색 그라데이션(`MeshGradient`)으로.
public enum DSColorStage: Int, CaseIterable, Sendable {
    case now = 0
    case oklchAndNeutral
    case chromaFloor
    case mesh

    public var title: String {
        switch self {
        case .now: "지금"
        case .oklchAndNeutral: "1+2"
        case .chromaFloor: "1+2+3"
        case .mesh: "1~4"
        }
    }

    var usesOKLCHMix: Bool { rawValue >= 1 }
    var neutralizesGrays: Bool { rawValue >= 1 }
    var floorsChroma: Bool { rawValue >= 2 }
    var usesMesh: Bool { rawValue >= 3 }

    #if DEBUG
        private static let lock = NSLock()
        nonisolated(unsafe) private static var stored = DSColorStage.now

        public static var current: DSColorStage {
            get { lock.withLock { stored } }
            set { lock.withLock { stored = newValue } }
        }
    #else
        public static var current: DSColorStage { .now }
    #endif
}
