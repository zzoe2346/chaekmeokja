import SwiftUI

/// 숫자 칸 줄. 독서 끝(S11)의 읽은 시간, 찍은 사진, 남긴 문장 같은 값과 이름을 나란히 둔다(SEO-232).
/// 보통 글자 크기는 가로로 세우고 칸 사이에 줄을 긋는다. 접근성 크기에서는 칸이 눌리지 않게 위아래로 쌓는다(H-12).
/// 면과 바깥 여백은 쓰는 곳이 정한다.
public struct StatLine: View {
    /// 칸 하나의 값과 이름.
    public struct Item: Equatable, Sendable {
        public let value: String
        public let label: String

        public init(value: String, label: String) {
            self.value = value
            self.label = label
        }
    }

    /// 칸 하나. 값은 한 줄이고, 칸보다 길면 글자를 줄인다("1시간 16분", ACT-05).
    public struct Cell: View {
        let item: Item

        public init(_ item: Item) {
            self.item = item
        }

        public var body: some View {
            VStack(spacing: DSSpacing.s1) {
                Text(item.value)
                    .dsTextStyle(.number)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(item.label)
                    .dsTextStyle(.note)
                    .foregroundStyle(DSColor.inkSecondary)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        }
    }

    private let cells: AnyView
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// 칸(`Cell`)을 쓰는 곳이 놓는다. 칸 사이 줄은 이 부품이 긋는다.
    public init(@ViewBuilder cells: () -> some View) {
        self.cells = AnyView(cells())
    }

    /// 값과 이름만 넘기면 칸을 차례로 만든다.
    public init(_ items: [Item]) {
        self.init {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Cell(item)
            }
        }
    }

    /// 이 글자 크기에서 위아래로 쌓는지. 접근성 크기만.
    public static func isVertical(_ size: DynamicTypeSize) -> Bool {
        size.isAccessibilitySize
    }

    public var body: some View {
        layout {
            Group(subviews: cells) { subviews in
                ForEach(Array(subviews.enumerated()), id: \.element.id) { index, subview in
                    if index > 0 { Divider() }
                    subview
                }
            }
        }
    }

    private var layout: AnyLayout {
        Self.isVertical(dynamicTypeSize)
            ? AnyLayout(VStackLayout(spacing: DSSpacing.s3))
            // 값이 줄어들어도 이름이 같은 선에 서게 아래로 맞춘다(ACT-05).
            : AnyLayout(HStackLayout(alignment: .bottom, spacing: 0))
    }
}
