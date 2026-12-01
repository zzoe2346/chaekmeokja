import Foundation
import Testing

/// 화면이 처리 중 표시와 작은 표지 부품에 이어졌는지 소스로 본다(SEO-231). 값과 동작은 화면 모델 테스트
/// (`LoadingMoreRowTests`, `BookPickerStartingRowTests`, `BusyButtonTests` 등)가 보고, 여기서는 화면에만 보이는 것
/// (부품을 쓰는지, `ProgressView` 겹침이 없는지, 위 막대 문구)만 본다. 셈마다 대조군을 붙인다.
@Suite
struct BusyRowsSourceTests {
    private static let features = "Chaekmeokja/Features/"
    private static let mySentences = features + "MySentences/MySentencesView.swift"
    private static let bookFilter = features + "MySentences/BookFilterSheet.swift"
    private static let bookPicker = features + "BookPicker/BookPickerSheet.swift"
    private static let library = features + "Library/LibraryView.swift"
    private static let bookAdd = features + "Library/BookAddView.swift"
    private static let actionList = features + "Actions/ActionListView.swift"
    private static let bookDetail = features + "BookDetail/BookDetailView.swift"
    private static let deleteReason = features + "AccountDelete/DeleteReasonView.swift"
    private static let settings = features + "Settings/SettingsView.swift"

    private static func code(_ path: String) throws -> String {
        DSSource.code(try MovedCopy.read(path))
    }

    /// `Button(…)`·`Button { … }`으로 시작하는 식마다 그 식 끝까지(뒤 클로저, `label:`, `.수식어(…)` 사슬).
    private static func buttons(in code: String) -> [String] {
        (MovedCopy.standaloneRanges(of: "Button(", in: code) + MovedCopy.standaloneRanges(of: "Button {", in: code))
            .map { MovedCopy.viewExpression(from: $0.lowerBound, in: code) }
    }

    // MARK: - V1 목록 끝 돌림표

    @Test(
        "SEO-231 V1 문장 탭·책 고르기(읽는 중, 다 읽은 책)·서재 다 읽은 책·해보기 목록 소스 → DSLoadingMoreRow()를 각 이어 받기 값과 함께 씀. 대조군: 이어 받기가 없는 설정 화면은 0번"
    )
    func loadingMoreRowsUseTheComponent() throws {
        let checks: [(path: String, flags: [String], rows: Int)] = [
            (Self.mySentences, ["isLoadingMore"], 1),
            (Self.bookPicker, ["isLoadingMoreReading", "isLoadingMoreFinished"], 2),
            (Self.library, ["isLoadingMoreFinished"], 1),
            (Self.actionList, ["isLoadingMore"], 1),
        ]
        for check in checks {
            let code = try Self.code(check.path)
            #expect(DSSource.callCount(of: "DSLoadingMoreRow", in: code) >= check.rows, "\(check.path)")
            for flag in check.flags {
                #expect(DSSource.wordCount(of: flag, in: code) >= 1, "\(check.path): \(flag)")
            }
        }

        // 대조군
        let settings = try Self.code(Self.settings)
        #expect(DSSource.callCount(of: "DSLoadingMoreRow", in: settings) == 0)
    }

    // MARK: - V2 누른 책 줄

    @Test(
        "SEO-231 V2 책 고르기 소스 → startingBookId로 누른 줄을 가리고 isStarting으로 목록을 끔. 대조군: 서재 화면에는 startingBookId 0번"
    )
    func bookPickerMarksStartingRow() throws {
        let picker = try Self.code(Self.bookPicker)
        #expect(DSSource.wordCount(of: "startingBookId", in: picker) >= 1)
        #expect(DSSource.wordCount(of: "isStarting", in: picker) >= 1)

        // 대조군
        let library = try Self.code(Self.library)
        #expect(DSSource.wordCount(of: "startingBookId", in: library) == 0)
    }

    // MARK: - V3 작은 표지

    @Test(
        "SEO-231 V3 책 고르기·책 거르기·서재(다 읽은 책) 소스 → BookCover(.s, …)를 씀. 대조군: 서재의 읽고 있는 책 칸은 큰 표지라 BookCover( 수가 BookCover(.s 수보다 많음"
    )
    func bookRowsUseSmallCover() throws {
        for path in [Self.bookPicker, Self.bookFilter, Self.library] {
            let code = try Self.code(path)
            #expect(DSSource.count(of: "BookCover(.s", in: code) >= 1, "\(path)")
        }

        // 대조군
        let library = try Self.code(Self.library)
        #expect(
            DSSource.callCount(of: "BookCover", in: library) > DSSource.count(of: "BookCover(.s", in: library))
    }

    // MARK: - V5 책 추가 위 막대와 카운터

    @Test(
        "SEO-231 V5 책 추가 소스 → .cancellationAction ToolbarItem의 문구 \"취소\"(\"닫기\" 아님), titleCounterText를 씀. 카탈로그 library.bookAdd.cancel \"취소\", library.add.titleCounter \"%1$lld / %2$lld\""
    )
    func bookAddCancelAndCounter() throws {
        let symbols = try MovedCopy.symbolValues()
        let code = try MovedCopy.code(Self.bookAdd)
        let cancelItems = MovedCopy.calls(named: "ToolbarItem", in: code).filter { $0.contains(".cancellationAction") }
        try #require(cancelItems.count >= 1)
        for item in cancelItems {
            let values = MovedCopy.usedValues(in: item, symbols: symbols)
            #expect(values.contains("취소"), "\(item)")
            // 대조군: 닫기 버튼이 아니다
            #expect(!values.contains("닫기"), "\(item)")
        }
        #expect(DSSource.wordCount(of: "titleCounterText", in: code) >= 1)

        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["library.bookAdd.cancel"] == ["취소"])
        #expect(catalog.koValues["library.add.titleCounter"] == ["%1$lld / %2$lld"])
    }

    // MARK: - V6 같은 책 줄

    @Test(
        "SEO-231 V6 책 추가 소스 → duplicateBook 줄에 BookCover(.s, …), startDuplicate 버튼은 .dsCapsule(.filled)이고 문구 \"이 책으로 독서 시작\". 대조군: 그 버튼에 \"그 책으로 독서 시작\" 없음"
    )
    func bookAddDuplicateRow() throws {
        let symbols = try MovedCopy.symbolValues()
        let code = try MovedCopy.code(Self.bookAdd)
        #expect(DSSource.wordCount(of: "duplicateBook", in: code) >= 1)
        #expect(DSSource.count(of: "BookCover(.s", in: code) >= 1)
        let startButtons = Self.buttons(in: code).filter { $0.contains("startDuplicate") }
        try #require(startButtons.count == 1)
        #expect(MovedCopy.count(of: ".dsCapsule(.filled)", in: startButtons[0]) == 1)
        #expect(MovedCopy.shownCount(of: "이 책으로 독서 시작", in: startButtons[0], symbols: symbols) == 1)
        // 대조군
        #expect(MovedCopy.shownCount(of: "그 책으로 독서 시작", in: startButtons[0], symbols: symbols) == 0)
    }

    // MARK: - V7 책 상세 메뉴 아이콘

    @Test(
        "SEO-231 V7 책 상세 소스 → 메뉴의 상태 바꾸기는 menuStatusIcon을 아이콘으로 씀. 대조군: 문구는 그대로 menuStatusTitle"
    )
    func bookDetailMenuUsesStatusIcon() throws {
        let code = try Self.code(Self.bookDetail)
        #expect(DSSource.wordCount(of: "menuStatusIcon", in: code) >= 1)
        // 대조군
        #expect(DSSource.wordCount(of: "menuStatusTitle", in: code) >= 1)
    }

    // MARK: - V8 계정 지우기

    @Test(
        "SEO-231 V8 계정 지우기 소스 → ProgressView 0번, \"계속\" 버튼 라벨 DSBusyLabel(…, isBusy: model.isDeleting), 화면 .disabled(model.isDeleting). 대조군: 셈은 ScreenLaunch의 ProgressView를 찾음"
    )
    func accountDeleteBusyInsideButton() throws {
        let code = try Self.code(Self.deleteReason)
        #expect(DSSource.count(of: "ProgressView", in: code) == 0)
        let continueLabels = MovedCopy.calls(named: "DSBusyLabel", in: code).filter {
            $0.contains("accountDeleteContinue")
        }
        try #require(continueLabels.count == 1)
        #expect(DSSource.count(of: "isBusy: model.isDeleting", in: continueLabels[0]) == 1)
        #expect(DSSource.count(of: ".disabled(model.isDeleting)", in: code) >= 1)

        // 대조군
        let launch = try Self.code("Chaekmeokja/DebugOnly/ScreenLaunch.swift")
        #expect(DSSource.count(of: "ProgressView", in: launch) >= 1)
    }

    // MARK: - V9 주 버튼 돌림표

    @Test(
        "SEO-231 V9 책 추가 주 버튼 → DSBusyLabel(…, isBusy: model.isBusy), 서재 떠 있는 버튼 → DSBusyLabel과 isStartButtonBusy. 대조군: 주 버튼이 없는 책 거르기 시트는 DSBusyLabel 0번"
    )
    func busyPrimaryButtons() throws {
        let bookAdd = try Self.code(Self.bookAdd)
        let addButtons = Self.buttons(in: bookAdd).filter { $0.contains("model.add()") }
        try #require(addButtons.count == 1)
        let addLabels = MovedCopy.calls(named: "DSBusyLabel", in: addButtons[0])
        #expect(addLabels.count == 1)
        #expect(addLabels.contains { DSSource.count(of: "isBusy: model.isBusy", in: $0) == 1 })

        let library = try Self.code(Self.library)
        let startButtons = Self.buttons(in: library).filter { $0.contains("tapStartButton()") }
        try #require(startButtons.count >= 1)
        let startLabels = startButtons.flatMap { MovedCopy.calls(named: "DSBusyLabel", in: $0) }
        #expect(startLabels.count >= 1)
        #expect(startLabels.contains { DSSource.wordCount(of: "isStartButtonBusy", in: $0) == 1 })

        // 대조군
        let filter = try Self.code(Self.bookFilter)
        #expect(DSSource.callCount(of: "DSBusyLabel", in: filter) == 0)
    }
}
