import APIClient
import Foundation
import Observation
import Testing

@testable import Chaekmeokja

/// SEO-231이 더한 `-screen X -state Y` 상태(처리 중 표시)와 바뀐 `duplicate`. 연 앱의 `DataStore`·가짜로 화면 모델을
/// 만들어, 그 상태가 보이는지(이어 받기·시작·지우기·추가가 끝나지 않는지, 검색 결과 없음, 같은 책 줄) 본다.
///
/// 화면이 보일 때 저절로 하는 일(끝 줄이 보여 다음 쪽 받기 등)은 테스트가 화면 대신 한다. 기다림은 시계가 아니라
/// 화면 모델 값이 바뀔 때(Observation)마다 다시 보고, 끝나지 않았음은 넉넉히 양보한 뒤(`BookPickerWaiting.settle`) 본다.
@Suite
@MainActor
struct BusyRowsScreenStateTests {
    private static func opened(_ screen: Screen, state: ScreenState = .standard) async -> ScreenLaunch {
        let launch = ScreenLaunch(screen, state: state)
        await launch.open()
        return launch
    }

    /// `condition`이 참이 될 때까지 기다린다. 화면 모델 값이 바뀔 때마다 다시 본다. 오지 않으면 끝나지 않으니
    /// 테스트에 `.timeLimit`를 둔다.
    private static func until(_ condition: @escaping @MainActor () -> Bool) async {
        while !condition() {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                withObservationTracking {
                    _ = condition()
                } onChange: {
                    continuation.resume()
                }
            }
        }
    }

    private static func hasEntry(_ screen: Screen, _ state: ScreenState) -> Bool {
        ScreenCatalog.entries.contains { $0.screen == screen && $0.state == state }
    }

    // MARK: loadingMore

    @Test(
        "SEO-231 -screen highlights -state loadingMore → 문장 탭 끝 줄이 보이면 다음 쪽이 오지 않아 isLoadingMore true로 남음, 카탈로그 줄. 대조군: standard → 끝 줄이 보여도 false",
        .timeLimit(.minutes(1))
    )
    func highlightsLoadingMore() async throws {
        let launch = await Self.opened(.highlights, state: .loadingMore)
        #expect(launch.state == .loadingMore)
        #expect(launch.appModel.selectedTab == .highlights)
        let model = MySentencesModel(store: launch.appModel.dataStore)
        await model.onAppear()
        let lastID = try #require(model.rows.last?.id)

        Task { await model.rowDidAppear(id: lastID) }
        await Self.until { model.isLoadingMore }
        await BookPickerWaiting.settle()

        #expect(model.isLoadingMore == true)
        #expect(Self.hasEntry(.highlights, .loadingMore))

        // 대조군
        let standard = await Self.opened(.highlights)
        let standardModel = MySentencesModel(store: standard.appModel.dataStore)
        await standardModel.onAppear()
        let standardLastID = try #require(standardModel.rows.last?.id)
        await standardModel.rowDidAppear(id: standardLastID)

        #expect(standardModel.isLoadingMore == false)
    }

    @Test(
        "SEO-231 -screen bookPicker -state loadingMore → 책 고르기 목록 끝에서 다음 쪽이 오지 않아 isLoadingMoreReading 또는 isLoadingMoreFinished true로 남음, 카탈로그 줄. 대조군: standard → 둘 다 false",
        .timeLimit(.minutes(1))
    )
    func bookPickerLoadingMore() async throws {
        let launch = await Self.opened(.bookPicker, state: .loadingMore)
        #expect(launch.content == .sheet(.bookPicker))
        let picker = launch.bookPickerModel
        await picker.onAppear()

        // 화면이 하듯 두 목록의 끝에 닿는다.
        Task { await picker.loadMoreReading() }
        Task {
            await picker.expandFinished()
            await picker.loadMoreFinished()
        }
        await Self.until { picker.isLoadingMoreReading || picker.isLoadingMoreFinished }
        await BookPickerWaiting.settle()

        #expect(picker.isLoadingMoreReading || picker.isLoadingMoreFinished)
        #expect(Self.hasEntry(.bookPicker, .loadingMore))

        // 대조군
        let standard = await Self.opened(.bookPicker)
        let standardPicker = standard.bookPickerModel
        await standardPicker.onAppear()
        await standardPicker.loadMoreReading()
        await standardPicker.expandFinished()
        await standardPicker.loadMoreFinished()

        #expect(standardPicker.isLoadingMoreReading == false)
        #expect(standardPicker.isLoadingMoreFinished == false)
    }

    @Test(
        "SEO-231 -screen actions -state loadingMore → 해보기 탭 끝 줄이 보이면 다음 쪽이 오지 않아 isLoadingMore true로 남음, 카탈로그 줄. 대조군: standard → 끝 줄이 보여도 false",
        .timeLimit(.minutes(1))
    )
    func actionsLoadingMore() async throws {
        let launch = await Self.opened(.actions, state: .loadingMore)
        #expect(launch.appModel.selectedTab == .actions)
        let list = ActionListModel(store: launch.appModel.dataStore)
        await list.appear()
        let lastID = try #require(list.todoRows.last?.id)

        Task { await list.rowDidAppear(id: lastID) }
        await Self.until { list.isLoadingMore }
        await BookPickerWaiting.settle()

        #expect(list.isLoadingMore == true)
        #expect(Self.hasEntry(.actions, .loadingMore))

        // 대조군
        let standard = await Self.opened(.actions)
        let standardList = ActionListModel(store: standard.appModel.dataStore)
        await standardList.appear()
        let standardLastID = try #require(standardList.todoRows.last?.id)
        await standardList.rowDidAppear(id: standardLastID)

        #expect(standardList.isLoadingMore == false)
    }

    // MARK: starting

    @Test(
        "SEO-231 -screen bookPicker -state starting → 첫 책을 누른 채 세션 시작이 끝나지 않음: startingBookId가 그 책, isStarting true, 카탈로그 줄. 대조군: standard에서 누름 → 끝나고 nil·false",
        .timeLimit(.minutes(1))
    )
    func bookPickerStarting() async throws {
        let launch = await Self.opened(.bookPicker, state: .starting)
        let picker = launch.bookPickerModel
        await picker.onAppear()
        let firstBookId = try #require(picker.lastReadBook?.id ?? picker.readingBooks.first?.id)

        // 연 상태가 아직 누르지 않았으면 화면 대신 첫 책을 누른다.
        if !picker.isStarting {
            Task { await picker.start(bookId: firstBookId) }
        }
        await Self.until { picker.startingBookId != nil }
        await BookPickerWaiting.settle()

        #expect(picker.startingBookId == firstBookId)
        #expect(picker.isStarting == true)
        #expect(Self.hasEntry(.bookPicker, .starting))

        // 대조군
        let standard = await Self.opened(.bookPicker)
        let standardPicker = standard.bookPickerModel
        await standardPicker.onAppear()
        let standardFirst = try #require(standardPicker.lastReadBook?.id ?? standardPicker.readingBooks.first?.id)
        await standardPicker.start(bookId: standardFirst)

        #expect(standardPicker.startingBookId == nil)
        #expect(standardPicker.isStarting == false)
    }

    // MARK: searchEmpty

    @Test(
        "SEO-231 -screen bookFilter -state searchEmpty → 책 거르기 bookOptions 0개, \"찾는 책이 없어요\", 카탈로그 줄. 대조군: standard → 책 있음, nil"
    )
    func bookFilterSearchEmpty() async {
        let launch = await Self.opened(.bookFilter, state: .searchEmpty)
        #expect(launch.content == .sheet(.bookFilter))
        let filter = launch.bookFilterModel
        await filter.openBookSheet()

        #expect(!filter.bookSearchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(filter.bookOptions.isEmpty)
        #expect(filter.bookSearchEmptyText == "찾는 책이 없어요")
        #expect(Self.hasEntry(.bookFilter, .searchEmpty))

        // 대조군
        let standard = await Self.opened(.bookFilter)
        let standardFilter = standard.bookFilterModel
        await standardFilter.openBookSheet()

        #expect(!standardFilter.bookOptions.isEmpty)
        #expect(standardFilter.bookSearchEmptyText == nil)
    }

    // MARK: deleting

    @Test(
        "SEO-231 -screen accountDelete -state deleting → 사유 고르고 지우기 → 끝나지 않아 isDeleting true로 남음, 카탈로그 줄. 대조군: standard → 끝나고 false",
        .timeLimit(.minutes(1))
    )
    func accountDeleteDeleting() async {
        let launch = await Self.opened(.accountDelete, state: .deleting)
        #expect(launch.content == .route(.accountDelete))
        let model = launch.appModel.makeAccountDeleteModel()
        model.select(.notUsing)
        await model.requestDelete()

        Task { await model.confirmDelete() }
        await Self.until { model.isDeleting }
        await BookPickerWaiting.settle()

        #expect(model.isDeleting == true)
        #expect(Self.hasEntry(.accountDelete, .deleting))

        // 대조군
        let standard = await Self.opened(.accountDelete)
        let standardModel = standard.appModel.makeAccountDeleteModel()
        standardModel.select(.notUsing)
        await standardModel.requestDelete()
        await standardModel.confirmDelete()

        #expect(standardModel.isDeleting == false)
    }

    // MARK: adding

    @Test(
        "SEO-231 -screen bookAdd -state adding → 책 추가가 끝나지 않아 isBusy true, 추가 꺼짐, 카탈로그 줄. 대조군: standard에서 \"데미안\" 추가 → 끝나고 isBusy false",
        .timeLimit(.minutes(1))
    )
    func bookAddAdding() async {
        let launch = await Self.opened(.bookAdd, state: .adding)
        #expect(launch.content == .sheet(.bookAdd))
        let sheet = launch.bookAddModel

        // 연 상태가 아직 누르지 않았으면 화면 대신 누른다.
        if !sheet.isBusy {
            if sheet.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { sheet.title = "데미안" }
            Task { await sheet.add() }
        }
        await Self.until { sheet.isBusy }
        await BookPickerWaiting.settle()

        #expect(sheet.isBusy == true)
        #expect(sheet.canAdd == false)
        #expect(Self.hasEntry(.bookAdd, .adding))

        // 대조군
        let standard = await Self.opened(.bookAdd)
        let standardSheet = standard.bookAddModel
        standardSheet.title = "데미안"
        await standardSheet.add()

        #expect(standardSheet.isBusy == false)
    }

    // MARK: duplicate

    @Test(
        "SEO-231 -screen bookAdd -state duplicate → 같은 책 줄 duplicateBook(bk_1, \"아주 작은 습관의 힘\", paletteIndex 4), \"이 책으로 독서 시작\" 보임, 추가 꺼짐. 대조군: standard → nil"
    )
    func bookAddDuplicateRow() async throws {
        let launch = await Self.opened(.bookAdd, state: .duplicate)
        let sheet = launch.bookAddModel

        let duplicate = try #require(sheet.duplicateBook)
        #expect(duplicate.bookId == "bk_1")
        #expect(duplicate.title == "아주 작은 습관의 힘")
        #expect(duplicate.paletteIndex == 4)
        #expect(sheet.showsStartDuplicate == true)
        #expect(sheet.canAdd == false)

        // 대조군
        let standard = await Self.opened(.bookAdd)
        #expect(standard.bookAddModel.duplicateBook == nil)
    }
}
