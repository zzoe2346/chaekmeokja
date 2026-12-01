import SwiftUI

/// 내용 화면의 소제목(SEO-252). 카드 밖, 고딕 17pt SemiBold(`itemTitle`), `ink` 색 하나로 쓴다.
/// 서재·내 문장·해보기와 상세, 시트, 세션 화면이 같이 쓴다. 입력·설정 화면의 작은 회색 머리는 시스템 `Section` 머리를 그대로 둔다.
/// 목록에서는 `Section { } header: { DSSectionHeader(...) }`로 쓴다. VoiceOver는 머리글로 읽는다.
public struct DSSectionHeader: View {
    /// 글자 역할.
    public static let textStyle: DSTextStyle = .itemTitle
    /// 글자 색.
    public static let color: DSColorToken = .ink

    let title: String

    public init(_ title: String) {
        self.title = title
    }

    public var body: some View {
        Text(title)
            .dsTextStyle(Self.textStyle)
            .foregroundStyle(Self.color.color)
            // 목록 머리의 대문자 바꾸기를 끈다.
            .textCase(nil)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}
