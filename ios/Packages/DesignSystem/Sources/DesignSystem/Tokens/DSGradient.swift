import SwiftUI
import UIKit

/// 면 전체를 칠하는 그라데이션 색 묶음. `dsShimmerSurface(_:cornerRadius:)`에 넘긴다.
/// 화면 모드와 상관없이 같은 색이고, 위 글자는 흰색(`onBrand`)이다.
public enum DSGradient {
    /// 노을: 코랄, 살구, 장밋빛. 홈에서 가장 먼저 눌러야 할 카드 하나(내 책 추가하기)에만 쓴다.
    public static let sunset: [Color] = [
        Color(uiColor: UIColor(red: 0xEE / 255, green: 0x5A / 255, blue: 0x48 / 255, alpha: 1)),
        Color(uiColor: UIColor(red: 0xF0 / 255, green: 0x8A / 255, blue: 0x3A / 255, alpha: 1)),
        Color(uiColor: UIColor(red: 0xE5 / 255, green: 0x48 / 255, blue: 0x7A / 255, alpha: 1)),
    ]
}
