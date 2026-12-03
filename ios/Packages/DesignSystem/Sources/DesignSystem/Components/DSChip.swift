import SwiftUI

/// 고르는 칩. 고른 것은 `brand-tint` 면과 `brand` 글자로 색만 바뀌고, 안 고른 것은 가는 테두리.
/// 여러 개 중에 고르는 자리가 쓴다. 상태만 알리는 칩은 `StatusChip`.
///
/// 글자 굵기와 기호는 고르기 전후가 같다(고른 칩에 기호를 붙이지 않는다, SEO-281). 바뀌면 칩 너비가 바뀌어 옆 칩이 밀린다.
public struct DSChip: View {
    public enum Kind: Equatable, Sendable {
        /// 고를 수 있는 칩.
        case choice(isOn: Bool)
        /// 새 칩을 더하는 칩. 점선 테두리와 더하기 기호.
        case add
    }

    /// 뷰가 그리는 값.
    public struct Parts: Equatable {
        public let foreground: DSColorToken
        public let fill: DSColorToken?
        public let stroke: DSColorToken?
        public let isDashed: Bool
        public let symbol: String?
        public let minHeight: CGFloat
    }

    let title: String
    let kind: Kind
    let action: @MainActor () -> Void

    public init(_ title: String, kind: Kind, action: @escaping @MainActor () -> Void) {
        self.title = title
        self.kind = kind
        self.action = action
    }

    public var parts: Parts {
        switch kind {
        case .choice(let isOn):
            isOn
                ? Parts(
                    foreground: .brand, fill: .brandTint, stroke: nil, isDashed: false, symbol: nil,
                    minHeight: DSSpacing.tapMin)
                : Parts(
                    foreground: .ink, fill: nil, stroke: .separator, isDashed: false, symbol: nil,
                    minHeight: DSSpacing.tapMin)
        case .add:
            Parts(
                foreground: .inkSecondary, fill: nil, stroke: .controlOff, isDashed: true, symbol: "plus",
                minHeight: DSSpacing.tapMin)
        }
    }

    private var isOn: Bool {
        if case .choice(let isOn) = kind { return isOn }
        return false
    }

    public var body: some View {
        let parts = parts
        Button(action: action) {
            HStack(spacing: DSSpacing.s1) {
                if let symbol = parts.symbol {
                    Image(systemName: symbol)
                        .dsTextStyle(.meta)
                        .fontWeight(.bold)
                        .accessibilityHidden(true)
                }
                Text(title)
            }
            .dsTextStyle(.body)
            .fontWeight(.semibold)
            .fixedSize()
            .padding(.horizontal, DSSpacing.s3)
            .frame(minHeight: parts.minHeight)
            .foregroundStyle(parts.foreground.color)
            .background {
                if let fill = parts.fill {
                    Capsule().fill(fill.color)
                }
            }
            .overlay {
                if let stroke = parts.stroke {
                    Capsule().strokeBorder(
                        stroke.color,
                        style: StrokeStyle(lineWidth: DSStroke.hairline, dash: parts.isDashed ? [3] : []))
                }
            }
            .contentShape(.capsule)
        }
        // 누름 반응은 면 전체가 눌리는 부품과 같은 `dsPressable()`.
        .dsPressable()
        .sensoryFeedback(.selection, trigger: isOn)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// 칩을 줄 끝에서 넘겨 쌓는 배치. 칩 묶음이 쓴다.
public struct DSFlowLayout: Layout {
    var spacing: CGFloat

    public init(spacing: CGFloat = DSSpacing.s2) {
        self.spacing = spacing
    }

    public func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? width, height: height)
    }

    public func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let last = rows[rows.count - 1]
            let needed = last.indices.isEmpty ? size.width : last.width + spacing + size.width
            if needed > width, !last.indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
