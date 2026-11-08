import SwiftUI

/// 찍은 사진 한 장을 가리키는 셀. 셀 전체가 원본 보기로 간다.
public struct PhotoCell: View {
    public struct Parts {
        /// "132쪽", 쪽을 모르면 "쪽 모름".
        public let pageText: String
        /// "1번째 사진"
        public let orderText: String
        public let hint: String
        public let chevronSymbol: String
        public let hasThumbnail: Bool
        public let tap: DSPartAction
    }

    /// 썸네일 크기(`design-system.md` "PhotoCell").
    static let thumbnailSize = CGSize(width: 40, height: 52)

    let thumbnail: Image?
    let page: Int?
    let order: Int
    let hint: String
    let onTap: @MainActor () -> Void

    public init(
        thumbnail: Image?, page: Int?, order: Int, hint: String, onTap: @escaping @MainActor () -> Void = {}
    ) {
        self.thumbnail = thumbnail
        self.page = page
        self.order = order
        self.hint = hint
        self.onTap = onTap
    }

    public var parts: Parts {
        let pageText = page.map { "\($0)쪽" } ?? "쪽 모름"
        let orderText = "\(order)번째 사진"
        return Parts(
            pageText: pageText,
            orderText: orderText,
            hint: hint,
            chevronSymbol: "chevron.right",
            hasThumbnail: thumbnail != nil,
            tap: DSPartAction(title: "\(pageText), \(orderText), \(hint)", perform: onTap)
        )
    }

    public var body: some View {
        let parts = parts
        Button(action: parts.tap.perform) {
            HStack(spacing: DSSpacing.s3) {
                thumbnailView
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(parts.pageText)
                            .font(.body)
                            .foregroundStyle(DSColor.ink)
                        Spacer(minLength: DSSpacing.s2)
                        Text(parts.orderText)
                            .font(.footnote)
                            .foregroundStyle(DSColor.inkSecondary)
                    }
                    Text(parts.hint)
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Image(systemName: parts.chevronSymbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DSColor.controlOff)
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, 10)
            .frame(minHeight: DSSpacing.tapMin)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(parts.tap.title)
        .accessibilityAddTraits(.isButton)
    }

    private var thumbnailView: some View {
        RoundedRectangle(cornerRadius: DSRadius.sm)
            .fill(DSColor.surfaceSunken)
            .overlay {
                if let thumbnail {
                    thumbnail.resizable().scaledToFill()
                }
            }
            .frame(width: Self.thumbnailSize.width, height: Self.thumbnailSize.height)
            .clipShape(.rect(cornerRadius: DSRadius.sm))
    }
}
