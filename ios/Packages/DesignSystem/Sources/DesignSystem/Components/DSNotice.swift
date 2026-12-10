import SwiftUI

/// 화면 가운데에 잠깐 뜨는 작은 확인 캡슐(방금 한 일이 됐다: 서랍에 넣었어요). 어두운 면에 아이콘과 한 줄.
/// 누를 것은 없다. 실행 취소나 실패 안내는 아래 띠 `DSToast`를 쓴다.
public struct DSNotice: View {
    let text: String
    let systemImage: String?

    public init(_ text: String, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    /// 캡슐 최소 높이. 글자를 키우면 더 커진다.
    public static var minHeight: CGFloat { 44 }

    public var body: some View {
        HStack(spacing: DSSpacing.s2) {
            if let systemImage {
                Image(systemName: systemImage)
                    .accessibilityHidden(true)
            }
            Text(text)
                .multilineTextAlignment(.center)
        }
        .dsTextStyle(.body)
        .fontWeight(.semibold)
        .foregroundStyle(DSColor.bg)
        .padding(.horizontal, DSSpacing.s5)
        .frame(minHeight: Self.minHeight)
        .background(DSColor.ink, in: Capsule())
        .padding(.horizontal, DSSpacing.s6)
        .accessibilityElement(children: .combine)
    }
}

/// 캡슐이 저절로 사라지는 시간. 아래 띠보다 짧다(읽을 것이 한 줄이고 누를 것이 없다).
public enum DSNoticeTiming {
    public static let autoDismiss: Duration = .seconds(2)
}

/// 캡슐을 화면 가운데에 띄우는 동작. 뜨면 VoiceOver로 읽고, VoiceOver가 꺼져 있으면 저절로 닫는다.
/// 캡슐을 누르면 바로 닫는다. 캡슐 밖은 누르는 것을 막지 않는다.
private struct DSNoticeModifier: ViewModifier {
    let text: String?
    let systemImage: String?
    let onDismiss: @MainActor () -> Void
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    func body(content: Content) -> some View {
        content.overlay {
            ZStack {
                if let text {
                    DSNotice(text, systemImage: systemImage)
                        .onTapGesture { onDismiss() }
                        .accessibilityAction(.escape) { onDismiss() }
                        .transition(DSTransition.fade)
                        .task(id: text) {
                            AccessibilityNotification.Announcement(text).post()
                            guard !voiceOverEnabled else { return }
                            try? await Task.sleep(for: DSNoticeTiming.autoDismiss)
                            guard !Task.isCancelled else { return }
                            onDismiss()
                        }
                }
            }
            .dsAnimation(value: text)
        }
    }
}

extension View {
    /// `text`가 있으면 화면 가운데에 확인 캡슐을 띄운다. 닫을 때 `onDismiss`로 `text`를 비운다.
    public func dsNotice(
        _ text: String?, systemImage: String? = nil, onDismiss: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(DSNoticeModifier(text: text, systemImage: systemImage, onDismiss: onDismiss))
    }
}
