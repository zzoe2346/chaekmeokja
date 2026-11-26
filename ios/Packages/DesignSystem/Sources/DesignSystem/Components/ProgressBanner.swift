import SwiftUI

/// 아직 처리 중인 사진 수. 모두 끝나면 보이지 않는다.
public struct ProgressBanner: View {
    public struct Parts: Equatable {
        public let isVisible: Bool
        public let title: String
        /// "3장 중 2장"
        public let countText: String
        /// 0...1
        public let fraction: Double
    }

    let done: Int
    let total: Int
    let title: String
    let countText: (_ total: Int, _ shown: Int) -> String

    /// `countText`는 전체 장 수와 보일 끝낸 장 수(0...전체)를 받아 "3장 중 2장" 같은 글자를 만든다.
    public init(done: Int, total: Int, title: String, countText: @escaping (_ total: Int, _ shown: Int) -> String) {
        self.done = done
        self.total = total
        self.title = title
        self.countText = countText
    }

    public var parts: Parts {
        let shown = min(max(done, 0), max(total, 0))
        let fraction = total > 0 ? Double(shown) / Double(total) : 0
        return Parts(
            isVisible: total > 0 && done < total,
            title: title,
            countText: countText(max(total, 0), shown),
            fraction: fraction
        )
    }

    public var body: some View {
        let parts = parts
        if parts.isVisible {
            VStack(spacing: DSSpacing.s2) {
                HStack {
                    Text(parts.title).fontWeight(.semibold)
                    Spacer(minLength: DSSpacing.s2)
                    Text(parts.countText)
                        .monospacedDigit()
                        .foregroundStyle(DSColor.inkSecondary)
                }
                .font(.footnote)
                GeometryReader { proxy in
                    Capsule()
                        .fill(DSColor.surfaceSunken)
                        .overlay(alignment: .leading) {
                            Capsule()
                                .fill(DSColor.brand)
                                .frame(width: proxy.size.width * parts.fraction)
                        }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, DSSpacing.s4)
            .padding(.vertical, DSSpacing.s3)
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(parts.title), \(parts.countText)")
        }
    }
}
