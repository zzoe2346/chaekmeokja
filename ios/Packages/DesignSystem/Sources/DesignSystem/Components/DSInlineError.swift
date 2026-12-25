import SwiftUI

/// 오류 한 줄이 생기고 없어지는 칸. 화면은 오류 줄(`DSInlineError`)을 직접 만들지 못하고 여기서 받아 놓는다.
/// 줄이 흐려지며 들어오고 둘레의 버튼과 목록이 함께 움직이는 일을 이 칸이 맡는다. 화면이 움직임을 따로 붙이지 않는다.
///
///     DSErrorHost(model.message, alignment: .center) { error in
///         VStack {
///             error
///             Button("저장") { … }
///         }
///     }
///
/// 줄과 함께 밀리는 것(버튼, 목록 전체)을 `content` 안에 둔다. 오류가 없으면 `error`는 nil이라 자리도 없다.
public struct DSErrorHost<Content: View>: View {
    let message: String?
    let alignment: DSInlineError.Alignment
    let content: (DSInlineError?) -> Content

    public init(
        _ message: String?, alignment: DSInlineError.Alignment = .leading,
        @ViewBuilder content: @escaping (DSInlineError?) -> Content
    ) {
        self.message = message
        self.alignment = alignment
        self.content = content
    }

    /// `content`에 넘기는 오류 줄. 문구가 없으면 nil.
    package var error: DSInlineError? {
        message.map { DSInlineError($0, alignment: alignment) }
    }

    public var body: some View {
        content(error)
            .dsAnimation(value: message)
    }
}

/// 입력이나 버튼 가까이에 붙는 짧은 에러 한 줄. 느낌표 기호와 `warning` 글자.
/// 저장 실패, 로그인 실패, 형식 오류처럼 방금 한 일이 안 됐음을 그 자리에서 알린다.
/// 화면 전체가 안 열렸을 때는 `DSErrorState`를 쓴다.
/// 화면에서는 만들 수 없고(`package`) `DSErrorHost`에서 받는다. 직접 만들면 움직임이 빠져 툭 나타난다.
public struct DSInlineError: View {
    /// 줄 맞춤. 버튼 위에 놓으면 가운데, 입력 칸 아래에 놓으면 왼쪽.
    public enum Alignment: Equatable, Sendable {
        case leading
        case center
    }

    let message: String
    let alignment: Alignment

    package init(_ message: String, alignment: Alignment = .leading) {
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
