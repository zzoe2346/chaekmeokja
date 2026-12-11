import SwiftUI
import UIKit

/// 홈에서 가장 먼저 눌러야 할 카드 하나(내 책 추가하기)의 면 색.
/// 화면 모드와 상관없이 같은 색이고, 위 글자는 흰색(`onBrand`)이다. 홈의 초록 버튼과 겹치지 않게 코랄.
public enum DSHighlightSurface {
    public static let coral = Color(uiColor: UIColor(red: 0xE8 / 255, green: 0x55 / 255, blue: 0x3F / 255, alpha: 1))
}
