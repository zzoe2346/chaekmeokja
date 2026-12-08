import SwiftUI

/// 한 번 더 손봐야 할 때만 띄우는 안내 카드와 해결 버튼. 주요 버튼은 하나다.
/// 화면 문구는 갖지 않는다. 앱이 `Copy`로 넘긴다.
public struct WarningCard: View {
    /// 앱이 넘기는 문구.
    public struct Copy: Sendable {
        public let title: String
        public let message: String
        public let primaryTitle: String
        /// 보조 동작 글자. 없는 보조 동작은 빈 글자로 보인다.
        public let secondaryTitles: [Secondary: String]

        public init(title: String, message: String, primaryTitle: String, secondaryTitles: [Secondary: String]) {
            self.title = title
            self.message = message
            self.primaryTitle = primaryTitle
            self.secondaryTitles = secondaryTitles
        }
    }

    public enum Kind: Equatable, Sendable {
        /// 흐린 사진(촬영 직후)
        case blurry
        /// 글자를 거의 못 읽은 사진(되짚어 보기)
        case unreadable

        public var iconSymbol: String {
            switch self {
            case .blurry: "exclamationmark.triangle"
            case .unreadable: "eye.slash"
            }
        }

        /// 보조 동작. 순서대로 보인다.
        public var secondaries: [Secondary] {
            switch self {
            case .blurry: [.useAsIs]
            case .unreadable: [.typeManually, .skip]
            }
        }
    }

    public enum Secondary: Hashable, Sendable {
        case useAsIs
        case typeManually
        case skip
    }

    public struct Parts {
        public let iconSymbol: String
        public let title: String
        public let message: String
        public let primary: DSPartAction
        public let secondaries: [DSPartAction]
    }

    let kind: Kind
    let copy: Copy
    let disabledSecondaries: Set<Secondary>
    let onPrimary: @MainActor () -> Void
    let onSecondary: @MainActor (Secondary) -> Void

    public init(
        kind: Kind,
        copy: Copy,
        disabledSecondaries: Set<Secondary> = [],
        onPrimary: @escaping @MainActor () -> Void,
        onSecondary: @escaping @MainActor (Secondary) -> Void
    ) {
        self.kind = kind
        self.copy = copy
        self.disabledSecondaries = disabledSecondaries
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    public var parts: Parts {
        let onSecondary = onSecondary
        return Parts(
            iconSymbol: kind.iconSymbol,
            title: copy.title,
            message: copy.message,
            primary: DSPartAction(title: copy.primaryTitle, perform: onPrimary),
            secondaries: kind.secondaries.map { secondary in
                DSPartAction(
                    title: copy.secondaryTitles[secondary] ?? "", isEnabled: !disabledSecondaries.contains(secondary)
                ) {
                    onSecondary(secondary)
                }
            }
        )
    }

    /// 아이콘 칸 폭. 기호마다 폭이 달라 글자 시작선이 어긋나지 않게 고정한다(QA 2026-11-13).
    @ScaledMetric(relativeTo: .title3) private var iconWidth: CGFloat = 28

    public var body: some View {
        let parts = parts
        VStack(spacing: DSSpacing.s3) {
            HStack(alignment: .top, spacing: DSSpacing.s3) {
                Image(systemName: parts.iconSymbol)
                    .font(.title3)
                    .frame(width: iconWidth)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(parts.title).font(.headline)
                    Text(parts.message)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .foregroundStyle(DSColor.warning)
            .wrapInWarningBox()
            .accessibilityElement(children: .combine)

            VStack(spacing: DSSpacing.s2) {
                Button(action: parts.primary.perform) {
                    Text(parts.primary.title).frame(maxWidth: .infinity)
                }
                .dsPrimary()
                ForEach(parts.secondaries.indices, id: \.self) { index in
                    let secondary = parts.secondaries[index]
                    Button(action: secondary.perform) {
                        Text(secondary.title).frame(maxWidth: .infinity)
                    }
                    .dsSecondary()
                    .disabled(!secondary.isEnabled)
                }
            }
        }
    }
}

/// 경고 바탕(`warning-tint`) 상자. 앱은 직접 쓰지 않고 `WarningCard`가 쓴다.
struct DSWarningBox<Content: View>: View {
    public enum Size: Equatable, Sendable {
        /// 카드: 안쪽 여백 s4, 큰 모서리.
        case regular
        /// 한 줄 띠: 안쪽 여백 s3, 중간 모서리.
        case compact
    }

    let size: Size
    let content: Content

    public init(size: Size = .regular, @ViewBuilder content: () -> Content) {
        self.size = size
        self.content = content()
    }

    public var body: some View {
        content
            .padding(size == .regular ? DSSpacing.s4 : DSSpacing.s3)
            .background(
                DSColor.warningTint, in: .rect(cornerRadius: size == .regular ? DSRadius.lg : DSRadius.md))
    }
}

extension View {
    fileprivate func wrapInWarningBox() -> some View {
        DSWarningBox { self }
    }
}
