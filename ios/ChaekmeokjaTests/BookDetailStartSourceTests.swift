import Foundation
import Testing

@Suite
struct BookDetailStartSourceTests {
    @Test(
        "LIB-07 V15 BookDetailView에 강조색 유리, book.fill, 글자 크기 상한, 아래 safeAreaInset이 각각 1번. 대조군: LibraryView 독서 시작 버튼에 같은 셋"
    )
    func startButtonMatchesLibrary() throws {
        let detail = try Self.source("Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        let library = try Self.source("Chaekmeokja/Features/Library/LibraryView.swift")

        // git grep과 같은 셈: 소스 글자 그대로 찾는다.
        let glass = ".dsGlass(prominent: true)"
        let symbol = "\"book.fill\""
        let typeLimit = ".dynamicTypeSize(...DynamicTypeSize.accessibility1)"
        let inset = ".safeAreaInset(edge: .bottom)"

        #expect(Self.count(of: glass, in: detail) == 1)
        #expect(Self.count(of: symbol, in: detail) == 1)
        #expect(Self.count(of: typeLimit, in: detail) == 1)
        #expect(Self.count(of: inset, in: detail) == 1)

        // 대조군: 서재의 독서 시작 버튼은 같은 셋을 쓴다.
        #expect(Self.count(of: glass, in: library) >= 1)
        #expect(Self.count(of: symbol, in: library) >= 1)
        #expect(Self.count(of: typeLimit, in: library) >= 1)
    }

    @Test(
        "LIB-07 V16 BookDetailView에 presentedSession, sessionDidClose()가 각각 1번 이상. 대조군: LibraryView에 presentedSession == nil 변화 처리"
    )
    func detailReloadsWhenSessionCloses() throws {
        let detail = try Self.source("Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        let library = try Self.source("Chaekmeokja/Features/Library/LibraryView.swift")

        #expect(Self.count(of: "presentedSession", in: detail) >= 1)
        #expect(Self.count(of: "sessionDidClose()", in: detail) >= 1)

        // 대조군: 서재는 세션 화면이 닫히는 변화를 듣는다.
        #expect(Self.count(of: "onChange(of: appModel.presentedSession == nil)", in: library) >= 1)
    }

    // MARK: - 소스 읽기

    /// `ios/` 기준 경로의 파일 글자.
    private static func source(_ path: String) throws -> String {
        let iosRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
        return try String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8)
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }
}
