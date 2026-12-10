import APIClient
import DesignSystem
import SwiftUI

/// 스캔 셔터 위 "넣을 곳" 띠. [서랍] · 최근 책 최대 3권 · [다른 책]. 고른 칸은 링으로 두른다.
/// VoiceOver는 칸 묶음을 "넣을 곳"으로 읽고, 고른 칸에 선택됨을 붙인다.
struct ScanTargetStrip: View {
    let model: ScanModel

    /// 칸 하나의 너비. 이름이 길면 이 너비에서 줄임표로 자른다.
    private static let slotWidth: CGFloat = 64
    /// 그림 칸의 높이. 작은 표지(`BookCover.s`)와 같다.
    private static let iconHeight: CGFloat = 52

    var body: some View {
        HStack(alignment: .top, spacing: DSSpacing.s2) {
            slot(
                label: String(localized: .scanTargetDrawer), isSelected: model.target == .drawer,
                action: { select(.drawer) }
            ) {
                symbol("tray")
            }
            ForEach(model.stripBooks, id: \.id) { book in
                slot(
                    label: book.title, isSelected: model.target == .book(id: book.id),
                    action: { select(.book(id: book.id)) }
                ) {
                    BookCover(
                        .s, title: book.title, paletteIndex: BookCoverPalette.index(for: book.id),
                        imageURL: book.coverUrl)
                }
            }
            slot(label: String(localized: .scanTargetOther), isSelected: nil, action: { model.openOtherBook() }) {
                symbol("magnifyingglass")
            }
        }
        .frame(maxWidth: .infinity)
        // 떠 있는 조작이라 큰 글자에서도 띠가 미리 보기를 덮지 않게 상한을 둔다(위 띠와 같다).
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, DSSpacing.s4)
        .padding(.top, DSSpacing.s3)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: .scanTargetGroup))
        .dsAnimation(value: model.stripBooks.map(\.id))
    }

    private func select(_ target: ScanModel.Target) {
        DSMotion.perform(DSMotion.press) { model.select(target) }
    }

    /// 칸 하나. `isSelected`가 nil이면 고르는 칸이 아니다([다른 책]).
    private func slot(
        label: String, isSelected: Bool?, action: @escaping () -> Void, @ViewBuilder icon: () -> some View
    ) -> some View {
        let selected = isSelected ?? false
        return Button(action: action) {
            VStack(spacing: DSSpacing.s1 + 2) {
                icon()
                    .frame(width: DSSpacing.tapMin, height: Self.iconHeight)
                    .overlay {
                        if selected {
                            RoundedRectangle(cornerRadius: DSRadius.sm + 3)
                                .stroke(DSColor.highlighterTip, lineWidth: DSStroke.regular)
                                .padding(-DSSpacing.s1)
                        }
                    }
                Text(label)
                    .dsTextStyle(.meta)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundStyle(selected ? DSColor.onCamera : DSColor.onCameraSecondary)
            }
            .frame(width: Self.slotWidth)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func symbol(_ name: String) -> some View {
        RoundedRectangle(cornerRadius: DSRadius.md)
            .fill(DSColor.cameraScrimLight)
            .overlay {
                RoundedRectangle(cornerRadius: DSRadius.md)
                    .stroke(DSColor.onCameraTertiary, lineWidth: DSStroke.hairline)
            }
            .overlay {
                Image(systemName: name)
                    .imageScale(.large)
                    .fontWeight(.semibold)
                    .foregroundStyle(DSColor.onCamera)
            }
            .accessibilityHidden(true)
    }
}
