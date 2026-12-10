import SwiftUI

/// 화면 아래에 잠깐 뜨는 안내 띠. 캡슐 유리 면, 왼쪽 글, 오른쪽에 버튼을 붙일 수 있다(실행 취소, 닫기).
/// 실행 취소처럼 누를 것이 붙을 때만 쓴다. 글만 알리는 안내(확인, 실패)는 가운데 캡슐 `.dsNotice`.
public struct DSToast<Trailing: View>: View {
    let text: String
    let trailing: Trailing

    public init(_ text: String, @ViewBuilder trailing: () -> Trailing) {
        self.text = text
        self.trailing = trailing()
    }

    /// 띠 최소 높이. 글자를 키우면 더 커진다.
    public static var minHeight: CGFloat { 52 }

    public var body: some View {
        HStack(spacing: DSSpacing.s2) {
            Text(text)
                .dsTextStyle(.body)
                .foregroundStyle(DSColor.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.leading, DSSpacing.s5)
        .padding(.trailing, DSSpacing.s2)
        .frame(maxWidth: .infinity, minHeight: Self.minHeight)
        .background(.regularMaterial, in: Capsule())
        .padding(.horizontal, DSSpacing.s4)
        .padding(.bottom, DSSpacing.s2)
        .accessibilityElement(children: .contain)
    }
}

extension DSToast where Trailing == EmptyView {
    /// 글만 있는 띠.
    public init(_ text: String) {
        self.init(text) { EmptyView() }
    }
}

/// 띠 오른쪽의 실행 취소 버튼. 누르면 되돌리고 띠를 닫는다.
public struct DSToastUndo {
    let label: String
    let action: @MainActor () -> Void

    /// `label`은 앱이 카탈로그 키로 넘긴다.
    public init(label: String, action: @escaping @MainActor () -> Void) {
        self.label = label
        self.action = action
    }

    /// 버튼을 누름. 되돌리기를 먼저 부르고 띠를 닫는다.
    @MainActor
    public func tap(dismiss: @MainActor () -> Void) {
        action()
        dismiss()
    }
}

/// 띠가 저절로 닫히는지. VoiceOver가 켜져 있으면 저절로 닫지 않는다(H-16).
public struct DSToastBehavior: Equatable, Sendable {
    let voiceOverEnabled: Bool

    public init(voiceOverEnabled: Bool) {
        self.voiceOverEnabled = voiceOverEnabled
    }

    /// 이 시간 뒤에 저절로 닫는다. `nil`이면 저절로 닫지 않는다.
    public var autoDismissAfter: Duration? {
        voiceOverEnabled ? nil : DSToastTiming.autoDismiss
    }
}

/// 띠가 저절로 닫히는 시간.
public enum DSToastTiming {
    public static let autoDismiss: Duration = .seconds(4)
}

/// 띠를 화면 아래에 띄우는 동작. 뜨면 VoiceOver로 읽고, VoiceOver가 꺼져 있으면 저절로 닫는다.
/// 띠를 누르거나 VoiceOver 닫기 몸짓을 하면 바로 닫는다. 실행 취소를 넘기면 오른쪽에 버튼이 붙는다.
private struct DSToastModifier: ViewModifier {
    let text: String?
    let undo: DSToastUndo?
    let onDismiss: @MainActor () -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content.safeAreaInset(edge: .bottom) {
            // 띠는 아래에서 올라오고 내려간다. 바깥 묶음이 값의 변화를 움직여 목록 아래 여백도 함께 줄고 는다.
            VStack(spacing: 0) {
                if let text {
                    toast(text)
                        .onTapGesture { onDismiss() }
                        .accessibilityAction(.escape) { onDismiss() }
                        .transition(DSTransition.rise)
                        .task(id: text) {
                            AccessibilityNotification.Announcement(text).post()
                            guard let delay = DSToastBehavior(voiceOverEnabled: voiceOverEnabled).autoDismissAfter
                            else { return }
                            try? await Task.sleep(for: delay)
                            guard !Task.isCancelled else { return }
                            onDismiss()
                        }
                }
            }
            .dsAnimation(value: text)
        }
    }

    private func toast(_ text: String) -> some View {
        DSToast(text) {
            if let undo {
                Button(undo.label) { undo.tap(dismiss: onDismiss) }
                    .fontWeight(.semibold)
                    .dsText()
                    .padding(.trailing, DSSpacing.s2)
            }
        }
    }
}

extension View {
    /// `text`가 있으면 화면 아래에 띠를 띄운다. 닫을 때 `onDismiss`로 `text`를 비운다.
    /// `undo`를 넘기면 띠 오른쪽에 실행 취소 버튼이 붙는다.
    public func dsToast(
        _ text: String?, undo: DSToastUndo? = nil, onDismiss: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(DSToastModifier(text: text, undo: undo, onDismiss: onDismiss))
    }
}
