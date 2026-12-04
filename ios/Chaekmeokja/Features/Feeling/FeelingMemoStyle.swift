import Foundation

/// 울림 장 한 줄 감상 칸의 모양. 셋을 써 보고 하나로 정하려고 둔다. Debug 빌드는 개발 도구에서 고르고,
/// Release는 늘 `.inline`이다.
enum FeelingMemoStyle: String, CaseIterable, Identifiable {
    /// A. 칩 아래 칸. 장은 스크롤 화면 하나이고 넘칠 때만 스크롤된다.
    case inline
    /// B. 칸을 누르면 기둥과 칩이 빠지고 문장과 칸만 남는다.
    case focus
    /// C. 칸은 미리보기이고, 누르면 아래에서 쓰기 시트가 올라온다.
    case sheet

    var id: String { rawValue }

    /// 개발 도구가 고른 값을 두는 곳.
    static let defaultsKey = "dev.feelingMemoStyle"

    static func current(_ defaults: UserDefaults = .standard) -> FeelingMemoStyle {
        #if DEBUG
            defaults.string(forKey: defaultsKey).flatMap(FeelingMemoStyle.init(rawValue:)) ?? .inline
        #else
            .inline
        #endif
    }
}
