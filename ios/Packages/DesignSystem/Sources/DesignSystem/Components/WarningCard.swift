import SwiftUI

/// 한 번 더 손봐야 할 때만 띄우는 안내 카드와 해결 버튼. 주요 버튼은 하나다.
public struct WarningCard: View {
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

        public var title: String {
            switch self {
            case .blurry: "흐리게 찍혔어요"
            case .unreadable: "글자를 잘 읽지 못했어요"
            }
        }

        public var message: String {
            switch self {
            case .blurry: "다시 찍을까요?"
            case .unreadable: "사진이 흐려서 표시한 문장을 찾지 못했어요. 어떻게 할까요?"
            }
        }

        public var primaryTitle: String { "다시 찍기" }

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

        public var title: String {
            switch self {
            case .useAsIs: "그대로 쓰기"
            case .typeManually: "직접 입력하기"
            case .skip: "건너뛰기"
            }
        }
    }

    public struct Parts {
        public let iconSymbol: String
        public let title: String
        public let message: String
        public let primary: DSPartAction
        public let secondaries: [DSPartAction]
    }

    let kind: Kind
    let disabledSecondaries: Set<Secondary>
    let onPrimary: @MainActor () -> Void
    let onSecondary: @MainActor (Secondary) -> Void

    public init(
        kind: Kind,
        disabledSecondaries: Set<Secondary> = [],
        onPrimary: @escaping @MainActor () -> Void,
        onSecondary: @escaping @MainActor (Secondary) -> Void
    ) {
        self.kind = kind
        self.disabledSecondaries = disabledSecondaries
        self.onPrimary = onPrimary
        self.onSecondary = onSecondary
    }

    public var parts: Parts {
        let onSecondary = onSecondary
        return Parts(
            iconSymbol: kind.iconSymbol,
            title: kind.title,
            message: kind.message,
            primary: DSPartAction(title: kind.primaryTitle, perform: onPrimary),
            secondaries: kind.secondaries.map { secondary in
                DSPartAction(title: secondary.title, isEnabled: !disabledSecondaries.contains(secondary)) {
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
            .padding(DSSpacing.s4)
            .background(DSColor.warningTint, in: .rect(cornerRadius: DSRadius.lg))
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
