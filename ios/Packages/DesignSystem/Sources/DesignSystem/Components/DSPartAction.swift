/// 컴포넌트 안에서 누를 수 있는 곳 하나. 뷰는 이 값의 `title`을 보이고 눌리면 `perform`을 부른다.
/// 테스트는 뷰를 탐색하지 않고 이 값으로 누를 곳과 동작을 본다.
public struct DSPartAction {
    public let title: String
    public let perform: @MainActor () -> Void

    public init(title: String, perform: @escaping @MainActor () -> Void) {
        self.title = title
        self.perform = perform
    }
}
