import SwiftUI

extension View {
    /// `AppModel.publish`로 알린 데이터 바뀜을 받는다.
    ///
    /// 화면은 자기가 보이는 종류만 골라 다시 받는다. `origin`이 알림의 표시와 같으면(이 화면이 보낸 알림) 부르지 않는다.
    /// 화면이 스택 아래에 깔려 있거나 다른 탭에 있어도 받는다. 그래서 돌아왔을 때 이미 새 값이다.
    func onDataChange(origin: UUID? = nil, perform: @escaping @MainActor (DataChange) -> Void) -> some View {
        modifier(DataChangeListener(origin: origin, perform: perform))
    }
}

private struct DataChangeListener: ViewModifier {
    @Environment(AppModel.self) private var appModel
    let origin: UUID?
    let perform: @MainActor (DataChange) -> Void

    func body(content: Content) -> some View {
        content.onChange(of: appModel.lastDataChange) { _, event in
            guard let event else { return }
            if let origin, event.origin == origin { return }
            perform(event.change)
        }
    }
}
