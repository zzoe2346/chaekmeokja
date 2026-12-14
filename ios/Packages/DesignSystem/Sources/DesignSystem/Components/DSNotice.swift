import SwiftUI
import UIKit

/// 화면 가운데에 잠깐 뜨는 작은 캡슐. 어두운 면에 아이콘과 한 줄이고 누를 것은 없다.
/// 방금 한 일이 됐다(서랍에 넣었어요)와 뒤에서 한 일이 안 됐다(설정을 바꾸지 못했어요)를 같은 자리, 같은 모양으로 보인다.
/// 화면은 직접 띄우지 않고 `.dsNotice(_:)`로 넘긴다. 앱에 하나인 `DSNoticeCenter`가 시트 위에서도 같은 자리에 띄운다.
public struct DSNotice: View {
    let text: String
    let systemImage: String?

    public init(_ text: String, systemImage: String? = nil) {
        self.text = text
        self.systemImage = systemImage
    }

    /// 캡슐 최소 높이. 글자를 키우면 더 커진다.
    public static var minHeight: CGFloat { DSSpacing.tapMin }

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

/// 캡슐이 무엇을 알리나. 모양은 같고 머무는 시간과 기본 아이콘만 다르다.
public enum DSNoticeTone: Equatable, Sendable {
    /// 방금 한 일이 됐다. 한 줄이라 짧게 머문다.
    case done
    /// 뒤에서 한 일(토글, 목록 스와이프, 감상 저장)이 안 됐다. 다시 할지 읽을 시간을 더 준다.
    case failure

    /// 저절로 사라지기까지. VoiceOver가 켜져 있으면 저절로 닫지 않는다.
    public var autoDismiss: Duration {
        switch self {
        case .done: .seconds(2)
        case .failure: .seconds(4)
        }
    }

    /// 아이콘을 넘기지 않았을 때 쓰는 아이콘.
    public var defaultSystemImage: String? {
        switch self {
        case .done: nil
        case .failure: "exclamationmark.circle"
        }
    }
}

/// 캡슐이 저절로 사라지는 시간(확인).
public enum DSNoticeTiming {
    public static let autoDismiss: Duration = DSNoticeTone.done.autoDismiss
}

/// 앱에 하나인 캡슐 자리. 한 번에 하나만 보이고, 새 캡슐이 오면 앞의 것을 닫고 바꾼다.
/// 닫힐 때(저절로, 누름, 바뀜) 그 캡슐을 띄운 화면의 `onDismiss`를 한 번 부른다.
@MainActor
@Observable
public final class DSNoticeCenter {
    public struct Item: Identifiable, Equatable {
        public let id = UUID()
        public let text: String
        public let systemImage: String?
        public let tone: DSNoticeTone

        public static func == (lhs: Item, rhs: Item) -> Bool { lhs.id == rhs.id }
    }

    /// 앱이 띄우는 자리. 화면은 환경 값 `dsNoticeCenter`로 받는다.
    public nonisolated static let shared = DSNoticeCenter()

    public private(set) var current: Item?
    @ObservationIgnored private var onDismiss: (@MainActor () -> Void)?

    public nonisolated init() {}

    /// 캡슐을 띄운다. 떠 있던 캡슐은 닫고 그 `onDismiss`를 부른다.
    @discardableResult
    public func show(
        _ text: String, systemImage: String? = nil, tone: DSNoticeTone = .done,
        onDismiss: (@MainActor () -> Void)? = nil
    ) -> Item.ID {
        let previous = self.onDismiss
        let item = Item(text: text, systemImage: systemImage ?? tone.defaultSystemImage, tone: tone)
        DSMotion.perform { current = item }
        self.onDismiss = onDismiss
        previous?()
        return item.id
    }

    /// `id` 캡슐이 아직 떠 있으면 닫는다. 이미 바뀌었으면 아무것도 하지 않는다.
    public func dismiss(_ id: Item.ID) {
        guard current?.id == id else { return }
        let callback = onDismiss
        onDismiss = nil
        DSMotion.perform { current = nil }
        callback?()
    }
}

extension EnvironmentValues {
    /// 화면이 캡슐을 넘기는 자리. 기본은 앱에 하나인 `DSNoticeCenter.shared`.
    @Entry public var dsNoticeCenter: DSNoticeCenter = .shared
}

/// 화면 값을 앱의 캡슐 자리로 넘긴다. 값이 생기면 띄우고, 캡슐이 닫히면 `onDismiss`로 값을 비운다.
private struct DSNoticeModifier: ViewModifier {
    let text: String?
    let systemImage: String?
    let tone: DSNoticeTone
    let onDismiss: @MainActor () -> Void
    @Environment(\.dsNoticeCenter) private var center

    func body(content: Content) -> some View {
        content.onChange(of: text, initial: true) { _, text in
            guard let text else { return }
            center.show(text, systemImage: systemImage, tone: tone, onDismiss: onDismiss)
        }
    }
}

extension View {
    /// `text`가 있으면 화면 가운데에 캡슐을 띄운다. 닫힐 때 `onDismiss`로 `text`를 비운다.
    /// 실패 안내는 `tone: .failure`(경고 아이콘, 4초).
    public func dsNotice(
        _ text: String?, systemImage: String? = nil, tone: DSNoticeTone = .done,
        onDismiss: @escaping @MainActor () -> Void
    ) -> some View {
        modifier(DSNoticeModifier(text: text, systemImage: systemImage, tone: tone, onDismiss: onDismiss))
    }

    /// 앱 루트에 한 번 붙인다. 앱 창 위에 투명한 창을 하나 더 두고 캡슐을 그린다.
    /// 그래서 시트와 전체 화면 위에서도 같은 자리에 뜨고, 캡슐 밖은 누르는 것을 막지 않는다.
    public func dsNoticeHost(_ center: DSNoticeCenter = .shared) -> some View {
        background(DSNoticeWindowInstaller(center: center).frame(width: 0, height: 0).accessibilityHidden(true))
    }
}

/// 캡슐을 그리는 화면. 캡슐 자리 하나를 따라 나타나고 사라진다.
struct DSNoticeOverlay: View {
    let center: DSNoticeCenter
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    var body: some View {
        ZStack {
            if let item = center.current {
                DSNotice(item.text, systemImage: item.systemImage)
                    .onTapGesture { center.dismiss(item.id) }
                    .accessibilityAction(.escape) { center.dismiss(item.id) }
                    .transition(DSTransition.fade)
                    .task(id: item.id) {
                        AccessibilityNotification.Announcement(item.text).post()
                        guard !voiceOverEnabled else { return }
                        try? await Task.sleep(for: item.tone.autoDismiss)
                        guard !Task.isCancelled else { return }
                        center.dismiss(item.id)
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .dsAnimation(value: center.current)
        // 캡슐이 뜰 때 한 번. 됐으면 성공, 안 됐으면 오류 진동.
        .sensoryFeedback(trigger: center.current?.id) { _, _ in
            center.current.map { DSHaptic.notice($0.tone) }
        }
    }
}

/// 루트 화면이 창에 붙으면 그 장면에 캡슐 창을 한 번 띄운다.
private struct DSNoticeWindowInstaller: UIViewRepresentable {
    let center: DSNoticeCenter

    func makeUIView(context: Context) -> InstallerView { InstallerView(center: center) }
    func updateUIView(_ uiView: InstallerView, context: Context) {}

    final class InstallerView: UIView {
        let noticeCenter: DSNoticeCenter
        init(center: DSNoticeCenter) {
            self.noticeCenter = center
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard let scene = window?.windowScene else { return }
            DSNoticeWindow.install(in: scene, center: noticeCenter)
        }
    }
}

/// 캡슐만 그리는 투명한 창. 캡슐만 누를 수 있고 나머지 터치는 아래 앱 창으로 넘긴다.
@MainActor
enum DSNoticeWindow {
    private static var windows: [ObjectIdentifier: UIWindow] = [:]

    static func install(in scene: UIWindowScene, center: DSNoticeCenter) {
        let key = ObjectIdentifier(scene)
        guard windows[key] == nil else { return }
        let window = PassthroughWindow(windowScene: scene)
        // 시트·전체 화면(앱 창 안)보다 위, 시스템 알림창보다 아래.
        window.windowLevel = .normal + 1
        let controller = UIHostingController(rootView: DSNoticeOverlay(center: center))
        controller.view.backgroundColor = .clear
        window.rootViewController = controller
        window.isHidden = false
        windows[key] = window
    }

    private final class PassthroughWindow: UIWindow {
        override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
            guard let hit = super.hitTest(point, with: event) else { return nil }
            return hit === rootViewController?.view ? nil : hit
        }
    }
}
