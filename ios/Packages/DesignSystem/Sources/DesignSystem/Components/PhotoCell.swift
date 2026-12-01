import SwiftUI

/// 찍은 사진 한 장을 가리키는 셀. 셀 전체가 원본 보기로 간다.
/// 썸네일은 쓰는 쪽이 그린다(기기 사진을 줄이거나 원본을 받아 줄이는 일은 화면 모델이 한다). 받기 전에는 `surface-sunken` 자리.
public struct PhotoCell<Thumbnail: View>: View {
    public struct Parts {
        /// 쪽수 글. 쪽을 모를 때의 글도 쓰는 쪽이 만든다.
        public let pageText: String
        /// 몇 번째 사진인지 알리는 글.
        public let orderText: String
        public let hint: String
        public let chevronSymbol: String
        public let hasThumbnail: Bool
        public let tap: DSPartAction
    }

    /// 기본 썸네일 크기.
    public static var defaultThumbnailSize: CGSize { CGSize(width: 40, height: 52) }

    let thumbnail: Thumbnail
    let hasThumbnail: Bool
    let thumbnailSize: CGSize
    let pageText: String
    let orderText: String
    let hint: String
    let onTap: @MainActor () -> Void

    /// 쪽수 글과 순서 글을 쓰는 쪽이 만든다. 썸네일 뷰가 스스로 받아 그릴 때(되짚어 보기).
    public init(
        pageText: String,
        orderText: String,
        hint: String,
        thumbnailSize: CGSize = Self.defaultThumbnailSize,
        onTap: @escaping @MainActor () -> Void = {},
        @ViewBuilder thumbnail: () -> Thumbnail
    ) {
        self.thumbnail = thumbnail()
        self.hasThumbnail = true
        self.thumbnailSize = thumbnailSize
        self.pageText = pageText
        self.orderText = orderText
        self.hint = hint
        self.onTap = onTap
    }

    fileprivate init(
        image: Thumbnail?, pageText: String, orderText: String, hint: String,
        onTap: @escaping @MainActor () -> Void
    ) where Thumbnail == AnyView {
        self.thumbnail = image ?? AnyView(EmptyView())
        self.hasThumbnail = image != nil
        self.thumbnailSize = Self.defaultThumbnailSize
        self.pageText = pageText
        self.orderText = orderText
        self.hint = hint
        self.onTap = onTap
    }

    public var parts: Parts {
        Parts(
            pageText: pageText,
            orderText: orderText,
            hint: hint,
            chevronSymbol: "chevron.right",
            hasThumbnail: hasThumbnail,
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
            .padding(.vertical, DSSpacing.s3)
            .frame(minHeight: DSSpacing.tapMin)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .dsCardShadow()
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
            .overlay { thumbnail }
            .frame(width: thumbnailSize.width, height: thumbnailSize.height)
            .clipShape(.rect(cornerRadius: DSRadius.sm))
    }
}

extension PhotoCell where Thumbnail == AnyView {
    /// 그림이 이미 있을 때. `thumbnail`이 `nil`이면 회색 자리만 그린다.
    public init(
        thumbnail: Image?, pageText: String, orderText: String, hint: String,
        onTap: @escaping @MainActor () -> Void = {}
    ) {
        self.init(
            image: thumbnail.map { AnyView($0.resizable().scaledToFill()) }, pageText: pageText, orderText: orderText,
            hint: hint, onTap: onTap)
    }
}
