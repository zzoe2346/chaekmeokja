import SwiftUI

/// 확인 창과 알림창의 버튼 하나. 누르면 창을 띄울 때의 대상(`Item`)을 받는다.
///
/// 시스템은 버튼을 누르면 창을 닫으며 화면의 값을 먼저 비운다. 동작이 화면 모델에서 대상을 다시 읽으면 빈 값을 보고
/// 아무 일도 하지 않는다(서랍 버리기). 그래서 대상은 늘 여기로 넘겨받는다.
public struct DSAlertButton<Item> {
    public let title: String
    public let role: ButtonRole?
    let action: @MainActor (Item) async -> Void

    /// 하지 않고 닫는 버튼("취소", "닫기"). 창은 저절로 닫히므로 동작을 넘기지 않는다.
    public static func cancel(_ title: String) -> Self {
        Self(title: title, role: .cancel) { _ in }
    }

    /// 되돌릴 수 없는 일("지우기", "버리기").
    public static func destructive(_ title: String, action: @escaping @MainActor (Item) async -> Void) -> Self {
        Self(title: title, role: .destructive, action: action)
    }

    /// 그 밖의 다음 할 일("주소 복사", "독서 끝").
    public static func plain(_ title: String, action: @escaping @MainActor (Item) async -> Void) -> Self {
        Self(title: title, role: nil, action: action)
    }

    /// 버튼을 눌렀을 때 하는 일.
    @MainActor
    public func perform(_ item: Item) async {
        await action(item)
    }
}

/// 창이 떠 있거나 닫히는 동안 보일 대상. 화면의 값이 먼저 비어도 마지막 대상을 쥐고 있어 글이 바뀌지 않는다.
struct DSAlertTarget<Item> {
    private(set) var last: Item?

    /// 지금 보일 대상. 떠 있으면 `item`, 닫히는 중이면 마지막 대상.
    func shown(_ item: Item?) -> Item? { item ?? last }

    /// 새 대상으로 띄울 때 기억한다. 닫히며 온 nil은 무시한다.
    mutating func remember(_ item: Item?) {
        if let item { last = item }
    }
}

extension View {
    /// 가운데 알림창. 확인(지우기, 버리기, 로그아웃)과 막힘 안내에 쓴다. 화면에서 `.alert(`를 직접 쓰지 않는다.
    ///
    /// `item`이 있으면 뜨고 없으면 닫힌다. 제목, 본문, 버튼은 띄울 때의 `item`을 받는다.
    /// - Parameter onDismiss: 창이 닫힐 때 한 번. 어느 버튼을 눌러도 불린다. 여기서 `item`을 비운다.
    public func dsAlert<Item>(
        item: Item?,
        title: @escaping (Item) -> String,
        message: @escaping (Item) -> String? = { _ in nil },
        onDismiss: @escaping @MainActor () -> Void,
        buttons: [DSAlertButton<Item>]
    ) -> some View {
        modifier(DSAlertModifier(item: item, title: title, message: message, onDismiss: onDismiss, buttons: buttons))
    }

    /// 대상이 따로 없는 알림창(로그아웃, 지금 화면의 책 지우기).
    public func dsAlert(
        _ title: String,
        isPresented: Bool,
        message: String? = nil,
        onDismiss: @escaping @MainActor () -> Void,
        buttons: [DSAlertButton<Void>]
    ) -> some View {
        dsAlert(
            item: isPresented ? () : nil, title: { _ in title }, message: { _ in message }, onDismiss: onDismiss,
            buttons: buttons)
    }

    /// 누른 버튼에서 펼쳐지는 확인 창. 쓰던 것을 버리고 시트를 닫을 때 쓴다. 화면에서 `.confirmationDialog(`를 직접 쓰지 않는다.
    /// 지우기처럼 서버의 것을 없애는 일은 `dsAlert`로 묻는다.
    public func dsCloseConfirm(
        _ title: String,
        isPresented: Binding<Bool>,
        message: String? = nil,
        buttons: [DSAlertButton<Void>]
    ) -> some View {
        confirmationDialog(title, isPresented: isPresented, titleVisibility: message == nil ? .automatic : .visible) {
            DSAlertButtons(buttons: buttons, item: ())
        } message: {
            if let message { Text(message) }
        }
    }
}

private struct DSAlertModifier<Item>: ViewModifier {
    let item: Item?
    let title: (Item) -> String
    let message: (Item) -> String?
    let onDismiss: @MainActor () -> Void
    let buttons: [DSAlertButton<Item>]
    @State private var target = DSAlertTarget<Item>()

    func body(content: Content) -> some View {
        let shown = target.shown(item)
        content
            .alert(
                shown.map(title) ?? "",
                isPresented: Binding(get: { item != nil }, set: { if !$0 { onDismiss() } }),
                presenting: shown
            ) { item in
                DSAlertButtons(buttons: buttons, item: item)
            } message: { item in
                if let message = message(item) { Text(message) }
            }
            .onChange(of: item != nil, initial: true) { target.remember(item) }
    }
}

private struct DSAlertButtons<Item>: View {
    let buttons: [DSAlertButton<Item>]
    let item: Item

    var body: some View {
        ForEach(buttons.indices, id: \.self) { index in
            Button(buttons[index].title, role: buttons[index].role) {
                Task { await buttons[index].perform(item) }
            }
        }
    }
}
