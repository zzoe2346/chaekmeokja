import SwiftUI

/// 카드 안 맨 위 소제목. 카드 밖 소제목(`DSSectionHeader`) 대신 쓴다. 고딕 `sectionTitle`(13 SemiBold), `inkSecondary`.
/// 목록에서는 `Section`의 첫 줄로 넣는다(`Section { DSCardTitle(...); 줄들 }`). 아래 줄과의 구분선은 그리지 않는다.
/// 스크롤 카드에서는 카드 안 맨 위에 두고 카드의 안쪽 여백을 따른다. VoiceOver는 머리글로 읽는다.
public struct DSCardTitle: View {
    /// 글자 역할.
    public static let textStyle: DSTextStyle = .sectionTitle
    /// 글자 색.
    public static let color: DSColorToken = .inkSecondary

    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .dsTextStyle(Self.textStyle)
            .foregroundStyle(Self.color.color)
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
            .listRowSeparator(.hidden, edges: .bottom)
    }
}
