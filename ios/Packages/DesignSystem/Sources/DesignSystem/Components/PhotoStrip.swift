import SwiftUI

/// 되짚어 보기 맨 위 사진 띠. 사진마다 작은 칸 하나에 썸네일과 상태 표시를 둔다.
/// 지금 사진은 `brand` 테. 칸을 누르면 그 사진으로 간다. 넘치면 가로로 밀고, 지금 사진이 보이게 맞춘다.
/// 썸네일은 쓰는 쪽이 그린다(기기 사진을 줄이거나 원본을 받아 줄이는 일은 화면 모델이 한다).
public struct PhotoStrip<Thumbnail: View>: View {
    /// 칸 오른쪽 아래 표시. 썸네일 타입과 상관없이 같은 타입이다.
    public typealias Status = PhotoStripStatus
    /// 칸 하나.
    public typealias Item = PhotoStripItem

    /// 뷰가 그리는 칸 값. 테스트는 뷰를 탐색하지 않고 이 값을 본다.
    public struct CellParts {
        public let id: String
        public let size: CGSize
        public let cornerRadius: CGFloat
        public let badgeSymbol: String
        public let badgeColor: DSColorToken
        /// 지금 사진만 `brand`.
        public let borderColor: DSColorToken?
        public let borderWidth: CGFloat
        public let accessibilityLabel: String
        /// VoiceOver "선택됨".
        public let isSelected: Bool
        public let tap: DSPartAction
    }

    /// 칸 크기. 찍은 사진 비율(약 3:4)에 맞춘 화면 크기 상수다.
    static var cellSize: CGSize { CGSize(width: 44, height: 58) }
    static var cellRadius: CGFloat { 7 }
    static var currentBorderWidth: CGFloat { 2 }
    /// 오른쪽 아래 표시 동그라미 지름.
    static var badgeSize: CGFloat { 18 }

    let items: [Item]
    let onSelect: @MainActor (String) -> Void
    let thumbnail: (Item) -> Thumbnail

    public init(
        items: [Item], onSelect: @escaping @MainActor (String) -> Void,
        @ViewBuilder thumbnail: @escaping (Item) -> Thumbnail
    ) {
        self.items = items
        self.onSelect = onSelect
        self.thumbnail = thumbnail
    }

    public var cells: [CellParts] {
        items.map { item in
            CellParts(
                id: item.id,
                size: Self.cellSize,
                cornerRadius: Self.cellRadius,
                badgeSymbol: item.status.symbol,
                badgeColor: item.status.color,
                borderColor: item.isCurrent ? .brand : nil,
                borderWidth: item.isCurrent ? Self.currentBorderWidth : 0,
                accessibilityLabel: item.accessibilityLabel,
                isSelected: item.isCurrent,
                tap: DSPartAction(title: item.accessibilityLabel, isEnabled: item.isEnabled) { [onSelect] in
                    onSelect(item.id)
                }
            )
        }
    }

    private var currentId: String? {
        items.first(where: \.isCurrent)?.id
    }

    public var body: some View {
        let cells = cells
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: DSSpacing.s2) {
                    ForEach(Array(zip(items, cells)), id: \.0.id) { item, cell in
                        cellView(item, cell)
                            .id(item.id)
                    }
                }
                // 지금 사진 테가 잘리지 않게 테 두께만큼 띄운다.
                .padding(.vertical, Self.currentBorderWidth)
                .padding(.horizontal, DSSpacing.s4)
            }
            .onAppear { scrollToCurrent(proxy, animated: false) }
            .onChange(of: currentId) { _, _ in scrollToCurrent(proxy, animated: true) }
        }
        // 상태가 바뀌면 표시만 바뀌고 칸 자리는 그대로다.
        .dsAnimation(value: items)
    }

    private func scrollToCurrent(_ proxy: ScrollViewProxy, animated: Bool) {
        guard let currentId else { return }
        if animated {
            DSMotion.perform(DSMotion.gentle) { proxy.scrollTo(currentId, anchor: .center) }
        } else {
            proxy.scrollTo(currentId, anchor: .center)
        }
    }

    private func cellView(_ item: Item, _ cell: CellParts) -> some View {
        Button(action: cell.tap.perform) {
            RoundedRectangle(cornerRadius: cell.cornerRadius)
                .fill(DSColor.surfaceSunken)
                .overlay { thumbnail(item) }
                .frame(width: cell.size.width, height: cell.size.height)
                .clipShape(.rect(cornerRadius: cell.cornerRadius))
                .overlay {
                    if let border = cell.borderColor {
                        RoundedRectangle(cornerRadius: cell.cornerRadius)
                            .strokeBorder(border.color, lineWidth: cell.borderWidth)
                    }
                }
                .overlay(alignment: .bottomTrailing) { badge(cell) }
                // 누르는 칸은 최소 높이를 채운다.
                .frame(minHeight: DSSpacing.tapMin)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(!cell.tap.isEnabled)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(cell.accessibilityLabel)
        .accessibilityAddTraits(cell.isSelected ? [.isButton, .isSelected] : .isButton)
    }

    private func badge(_ cell: CellParts) -> some View {
        Image(systemName: cell.badgeSymbol)
            .font(.caption2.weight(.bold))
            // 칸과 동그라미는 크기가 정해져 있어 기호도 글자 크기를 따라 커지지 않게 둔다(읽는 값은 칸 라벨이 맡는다).
            .dynamicTypeSize(.large)
            .foregroundStyle(cell.badgeColor == .brand || cell.badgeColor == .warning ? DSColor.onBrand : DSColor.ink)
            .frame(width: Self.badgeSize, height: Self.badgeSize)
            .background(badgeFill(cell), in: .circle)
            .overlay(Circle().strokeBorder(DSColor.surface, lineWidth: DSStroke.hairline))
            // 칸 안쪽 모서리에 둔다. 칸 밖으로 밀면 줄의 위아래 끝에서 잘린다.
            .padding(DSSpacing.s1)
            .accessibilityHidden(true)
    }

    private func badgeFill(_ cell: CellParts) -> Color {
        switch cell.badgeColor {
        case .brand, .warning: cell.badgeColor.color
        default: DSColor.surface
        }
    }
}

/// 칸 오른쪽 아래 표시.
public enum PhotoStripStatus: Equatable, Sendable {
    /// 다 읽음.
    case done
    /// 읽는 중.
    case reading
    /// 못 읽음.
    case unreadable
    /// 기기에서 올리는 중.
    case uploading

    public var symbol: String {
        switch self {
        case .done: "checkmark"
        case .reading: "ellipsis"
        case .unreadable: "exclamationmark"
        case .uploading: "arrow.up"
        }
    }

    public var color: DSColorToken {
        switch self {
        case .done: .brand
        case .reading, .uploading: .inkTertiary
        case .unreadable: .warning
        }
    }
}

/// 칸 하나. 읽어 주는 문구("2번째 사진, 다 읽음")는 앱이 카탈로그 키로 만든다.
public struct PhotoStripItem: Identifiable, Equatable, Sendable {
    public let id: String
    public let status: PhotoStripStatus
    public let isCurrent: Bool
    /// 끈 칸은 보이되 누를 수 없다(끝의 올리는 중 칸).
    public let isEnabled: Bool
    public let accessibilityLabel: String

    public init(
        id: String, status: PhotoStripStatus, isCurrent: Bool, isEnabled: Bool = true, accessibilityLabel: String
    ) {
        self.id = id
        self.status = status
        self.isCurrent = isCurrent
        self.isEnabled = isEnabled
        self.accessibilityLabel = accessibilityLabel
    }
}
