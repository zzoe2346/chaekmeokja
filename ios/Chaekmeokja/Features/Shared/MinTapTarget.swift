import DesignSystem
import SwiftUI

extension View {
    /// 보이는 크기와 자리는 그대로 두고 누르는 영역만 최소 44pt로 넓힌다.
    /// - Parameters:
    ///   - width: 보이는 너비. 모르면 nil(가로는 넓히지 않는다).
    ///   - height: 보이는 높이.
    func minTapTarget(width: CGFloat? = nil, height: CGFloat) -> some View {
        let dx = width.map { max(0, (Self.minTapSize - $0) / 2) } ?? 0
        let dy = max(0, (Self.minTapSize - height) / 2)
        return padding(.horizontal, dx)
            .padding(.vertical, dy)
            .contentShape(Rectangle())
            .padding(.horizontal, -dx)
            .padding(.vertical, -dy)
    }

    private static var minTapSize: CGFloat { DSSpacing.tapMin }
}
