import Testing

@testable import Chaekmeokja

@Suite
struct RootModelTests {
    @Test("IOS-01 V7 루트 화면 제목은 책먹자다")
    @MainActor
    func title() {
        #expect(RootModel().title == "책먹자")
    }
}
