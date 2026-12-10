import Foundation
import Testing

/// 처리 중 표시가 겹치지 않는지와 위 막대 문구를 소스로 본다. 값과 동작은 화면 모델 테스트
/// (`LoadingMoreRowTests`, `BookPickerStartingRowTests`, `BusyButtonTests` 등)가 보고, 여기서는 화면에만 보이는 것
/// (`ProgressView` 겹침이 없는지, 위 막대 문구)만 본다. 셈마다 대조군을 붙인다.
@Suite
struct BusyRowsSourceTests {
    private static let features = "Chaekmeokja/Features/"
    private static let bookAdd = features + "Library/BookAddView.swift"
    private static let deleteReason = features + "AccountDelete/DeleteReasonView.swift"

    private static func code(_ path: String) throws -> String {
        DSSource.code(try MovedCopy.read(path))
    }

    // MARK: - V5 책 추가 위 막대와 카운터

    @Test(
        "V5 책 추가 소스 → .cancellationAction ToolbarItem에 \"닫기\" 없음. 카탈로그 library.bookAdd.cancel \"취소\", library.add.titleCounter \"%1$lld / %2$lld\". 대조군: 볼 ToolbarItem 1개 이상"
    )
    func bookAddCancelAndCounter() throws {
        let symbols = try MovedCopy.symbolValues()
        let code = try MovedCopy.code(Self.bookAdd)
        let cancelItems = MovedCopy.calls(named: "ToolbarItem", in: code).filter { $0.contains(".cancellationAction") }
        // 대조군: 볼 항목이 있다(없으면 아래 금지가 헛돈다)
        try #require(cancelItems.count >= 1)
        for item in cancelItems {
            let values = MovedCopy.usedValues(in: item, symbols: symbols)
            // 닫기 버튼이 아니다
            #expect(!values.contains("닫기"), "\(item)")
        }

        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["library.bookAdd.cancel"] == ["취소"])
        #expect(catalog.koValues["library.add.titleCounter"] == ["%1$lld / %2$lld"])
    }

    // MARK: - V8 계정 지우기

    @Test(
        "V8 계정 지우기 소스 → ProgressView 0번. 대조군: 셈은 ScreenLaunch의 ProgressView를 찾음"
    )
    func accountDeleteBusyInsideButton() throws {
        let code = try Self.code(Self.deleteReason)
        #expect(DSSource.count(of: "ProgressView", in: code) == 0)

        // 대조군
        let launch = try Self.code("Chaekmeokja/DebugOnly/ScreenLaunch.swift")
        #expect(DSSource.count(of: "ProgressView", in: launch) >= 1)
    }
}
