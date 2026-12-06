import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 서재 탭(표지 책장): 읽는 중·다 읽음 거르기, 3권씩 선반, + 책 추가.
@Suite
@MainActor
struct ShelfModelTests {
    @Test(
        "서재 탭 → 읽는 중 [bk_1, bk_2] 한 선반, \"읽는 중 2\", \"다 읽음 1\" / 다 읽음 거르기 → [bk_3]. 대조군: 책 4권이면 선반 [3권, 1권]"
    )
    func shelvesFollowFilter() async throws {
        let server = StoreFakeBookServer()
        let model = ShelfModel(store: StoreBookFixtures.store(server))
        await model.onAppear()

        #expect(model.phase == .loaded)
        #expect(model.filter == .reading)
        #expect(model.shelves.map { $0.map(\.id) } == [["bk_1", "bk_2"]])
        #expect(model.filterTitle(.reading) == "읽는 중 2")
        #expect(model.filterTitle(.finished) == "다 읽음 1")
        #expect(model.emptyCopy == nil)

        model.select(.finished)
        #expect(model.shelves.map { $0.map(\.id) } == [["bk_3"]])

        // 대조군: 3권씩 끊는다.
        let four = (1...4).map {
            BookDetail(
                id: "bk_r\($0)", title: "책 \($0)", author: nil, status: .reading, highlightCount: 0, actionCount: 0,
                sessionTotal: 0, sessions: [])
        }
        let fourModel = ShelfModel(store: StoreBookFixtures.store(StoreFakeBookServer(four, lastReadAt: [:])))
        await fourModel.onAppear()
        #expect(fourModel.shelves.map(\.count) == [3, 1])
    }

    @Test(
        "서재 탭 + → 책 추가 시트(add 모드), 책 고르기 없이. 201 → 시트 닫힘, 읽는 중 거르기. 대조군: 누르기 전 시트 없음"
    )
    func plusOpensBookAdd() async throws {
        let server = StoreFakeBookServer()
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let model = ShelfModel(
            store: StoreBookFixtures.store(server), bookAddAPI: bookAddAPI, bookTitleMaxLength: 100,
            bookAuthorMaxLength: 100)
        await model.onAppear()
        model.select(.finished)

        // 대조군
        #expect(model.isBookAddPresented == false)
        #expect(model.bookAdd == nil)

        model.addBook()

        #expect(model.isBookAddPresented == true)
        let bookAdd = try #require(model.bookAdd)
        #expect(bookAdd.mode == .add)

        bookAdd.title = "새 책"
        await bookAdd.add()

        #expect(bookAddAPI.callCount == 1)
        #expect(model.isBookAddPresented == false)
        #expect(model.filter == .reading)
    }
}
