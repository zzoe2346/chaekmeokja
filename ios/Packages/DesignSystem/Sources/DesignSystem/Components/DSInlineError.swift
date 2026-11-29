import SwiftUI

/// 입력이나 버튼 가까이에 붙는 짧은 에러 한 줄. 느낌표 기호와 `warning` 글자.
/// 저장 실패, 로그인 실패, 형식 오류처럼 방금 한 일이 안 됐음을 그 자리에서 알린다.
/// 화면 전체가 안 열렸을 때는 `DSErrorState`를 쓴다.
public struct DSInlineError: View {
    /// 줄 맞춤. 버튼 위에 놓으면 가운데, 입력 칸 아래에 놓으면 왼쪽.
    public enum Alignment: Equatable, Sendable {
        case leading
        case center
    }

    let message: String
    let alignment: Alignment

    public init(_ message: String, alignment: Alignment = .leading) {
        self.message = message
        self.alignment = alignment
    }

    public static var symbol: String { "exclamationmark.circle.fill" }

    /// 기호와 글자 색.
    public var color: DSColorToken { .warning }

    public var body: some View {
        Label {
            Text(message)
                .multilineTextAlignment(alignment == .center ? .center : .leading)
        } icon: {
            Image(systemName: Self.symbol)
                .accessibilityHidden(true)
        }
        .dsTextStyle(.note)
        .foregroundStyle(color.color)
        .labelIconToTitleSpacing(DSSpacing.s1)
        .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
    }
}
