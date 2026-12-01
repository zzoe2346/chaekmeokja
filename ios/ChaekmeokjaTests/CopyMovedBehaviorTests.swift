import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 화면 문구를 카탈로그로 옮기며 지운 옛 테스트(SEO-161) 가운데 동작 판정이 있던 것.
/// 동작 판정은 그대로 옮기고, 소스 글자 판정은 생성 심볼로 바꿨다. 문구 글자 자체는 SEO-161 V7이 본다.
@Suite
@MainActor
struct CopyMovedBehaviorTests {
    @Test(
        "SEO-161 V10 (LIB-01 V10) readingBooks 20권, readingBookTotal 25 → \"5권 더 보기\", 누르면 nextCursor null까지 받아 25권 / 접기 → 20권, GET /books 0번 더, LibraryView에 .libraryCollapse 1번 이상. 대조군: readingBookTotal 20 → 버튼 없음, GET 0번"
    )
    func readingBooksExpandAndCollapse() async throws {
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let firstTwenty = BookListFixtures.books(from: 1, count: 20)
        let harness = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 25),
            booksAPI: FakeBookListAPI(reading: [
                BookPage(items: Array(firstTwenty.prefix(10)), nextCursor: "r1"),
                BookPage(items: Array(firstTwenty.suffix(10)), nextCursor: "r2"),
                BookPage(items: BookListFixtures.books(from: 21, count: 5), nextCursor: nil),
            ]),
            directory: directory.url
        )

        await harness.model.onAppear()

        #expect(harness.model.allReadingBooksText == "5권 더 보기")
        #expect(harness.model.showsAllReadingButton == true)
        #expect(harness.model.showsAllReadingBooks == false)
        #expect(harness.model.coverBooks.count == 20)
        #expect(harness.booksAPI.calls.isEmpty)

        await harness.model.showAllReadingBooks()

        let calls = harness.booksAPI.calls
        #expect(calls.count == 3)
        #expect(calls.allSatisfy { $0.status == .reading })
        #expect(calls.map(\.cursor) == [nil, "r1", "r2"])
        #expect(harness.model.showsAllReadingBooks == true)
        #expect(harness.model.coverBooks.map(\.id) == BookListFixtures.books(from: 1, count: 25).map(\.id))

        harness.model.hideAllReadingBooks()

        #expect(harness.model.showsAllReadingBooks == false)
        #expect(harness.model.coverBooks.map(\.id) == firstTwenty.map(\.id))
        #expect(harness.booksAPI.calls.count == 3)
        #expect(harness.model.allReadingBooksText == "5권 더 보기")

        let view = try MovedCopy.code("Chaekmeokja/Features/Library/LibraryView.swift")
        #expect(MovedCopy.count(of: "String(localized: .libraryCollapse)", in: view) >= 1)

        // 대조군: 받은 수와 전체 수가 같음
        let controlDirectory = TestDirectory()
        defer { controlDirectory.tearDown() }
        let control = BookListHarness(
            library: BookListFixtures.library(readingBooks: firstTwenty, readingBookTotal: 20),
            booksAPI: FakeBookListAPI(),
            directory: controlDirectory.url
        )

        await control.model.onAppear()

        #expect(control.model.allReadingBooksText == nil)
        #expect(control.model.showsAllReadingButton == false)
        #expect(control.booksAPI.calls.count == 0)
    }

    @Test(
        "SEO-161 V11 (LIB-04 V11) 기록 5개(3개 보임) → \"기록 2개 더 보기\" / 누르면 5개 / 접기 → ses_1~ses_3, \"기록 2개 더 보기\" 다시 보임, BookDetailView에 .bookDetailCollapse 1번 이상"
    )
    func sessionsExpandAndCollapse() async throws {
        let harness = BookDetailHarness(
            bookDetailAPI: FakeBookDetailAPI(
                .success(BookDetailFixtures.book(sessions: BookDetailFixtures.sessions(from: 1, count: 5)))))
        await harness.model.onAppear()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")

        harness.model.showAllSessions()

        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3", "ses_4", "ses_5"])
        #expect(harness.model.moreSessionsText == nil)

        harness.model.hideAllSessions()

        #expect(harness.model.showsAllSessions == false)
        #expect(harness.model.sessionRows.map(\.id) == ["ses_1", "ses_2", "ses_3"])
        #expect(harness.model.moreSessionsText == "기록 2개 더 보기")

        let view = try MovedCopy.code("Chaekmeokja/Features/BookDetail/BookDetailView.swift")
        #expect(MovedCopy.count(of: "String(localized: .bookDetailCollapse)", in: view) >= 1)
    }

    @Test(
        "SEO-161 V12 (ACT-02 V19) ActionSuggestModel.title \"이번 독서 문장으로 해볼 것\", \"오늘 먹은 문장으로\"가 소스와 카탈로그에 0번 / 503 → screenTitle \"제안을 만들지 못했어요\" / 제안 3개 → 늘 같은 제목. 대조군: X(role: .close)는 분기 밖, .actionSuggestSkip은 .unavailable 분기에도 있음"
    )
    func suggestTitleTellsWhatHappened() async throws {
        #expect(ActionSuggestModel.title == "이번 독서 문장으로 해볼 것")
        let symbols = try MovedCopy.symbolValues()
        var oldTitle = 0
        for file in try MovedCopy.swiftFiles(in: "Chaekmeokja") {
            oldTitle += MovedCopy.shownCount(of: "오늘 먹은 문장으로", in: try MovedCopy.code(file), symbols: symbols)
        }
        #expect(oldTitle == 0)
        #expect(try MovedCopy.catalogKeys(containing: "오늘 먹은 문장으로").isEmpty)
        // 대조군: 같은 셈이 새 제목은 찾는다.
        #expect(try MovedCopy.catalogKeys(containing: "이번 독서 문장으로 해볼 것").count >= 1)

        let failed = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        try #require(failed.model.phase == .unavailable)
        #expect(failed.model.cards.isEmpty)
        #expect(failed.model.screenTitle == "제안을 만들지 못했어요")

        let proposed = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(slots: [1, 2, 3])))
        try #require(proposed.model.phase == .proposed)
        #expect(proposed.model.cards.count == 3)
        #expect(proposed.model.screenTitle == "이번 독서 문장으로 해볼 것")

        let view = try MovedCopy.code("Chaekmeokja/Features/ActionSuggest/ActionSuggestView.swift")
        #expect(MovedCopy.count(of: "screenTitle", in: view) >= 1)

        #expect(MovedCopy.count(of: "role: .close", in: view) == 1)
        let closeHeads = MovedCopy.enclosingHeads(ofFirstLineContaining: "role: .close", in: view)
        try #require(!closeHeads.isEmpty, "role: .close 줄 없음")
        #expect(closeHeads.filter(MovedCopy.isBranchHead).isEmpty, "X를 감싼 분기: \(closeHeads)")

        let skipHeads = MovedCopy.enclosingHeadsOfEveryLine(
            containing: "String(localized: .actionSuggestSkip)", in: view)
        #expect(skipHeads.count >= 1)
        #expect(
            skipHeads.contains { heads in
                heads.contains { MovedCopy.isBranchHead($0) && $0.contains(".unavailable") }
            },
            "건너뛰기를 감싼 줄: \(skipHeads)")

        // 대조군: 감싼 줄 찾기가 상태 분기 안의 X를 잡는다.
        let gated = """
                .toolbar {
                    if model.phase == .proposed {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { model.close() }
                        }
                    }
                }
            """
        let gatedHeads = MovedCopy.enclosingHeads(ofFirstLineContaining: "role: .close", in: gated)
        #expect(gatedHeads.contains(where: MovedCopy.isBranchHead))
    }

    @Test(
        "SEO-161 V13 (LIB-08 V13) FirstBookSection에 TextField 1번, \"저자\" 0번, .autocorrectionDisabled() 1번, Button( 은 .libraryStartDuplicate 하나, .onSubmit 1번이고 그 안에 tapStartButton(). 대조군: 제목 \"\" → tapStartButton() 뒤 POST /books 0번"
    )
    func firstBookSectionHasTitleFieldOnly() async throws {
        let view = try MovedCopy.code("Chaekmeokja/Features/Library/LibraryView.swift")
        let section = try MovedCopy.structBody(named: "FirstBookSection", in: view)
        let symbols = try MovedCopy.symbolValues()

        #expect(MovedCopy.count(of: "TextField", in: section) == 1)
        #expect(MovedCopy.shownCount(of: "저자", in: section, symbols: symbols) == 0)
        #expect(MovedCopy.count(of: ".autocorrectionDisabled()", in: section) == 1)
        // 대조군: 같은 셈이 책 추가 화면의 저자 칸은 찾는다.
        let bookAdd = try MovedCopy.code("Chaekmeokja/Features/Library/BookAddView.swift")
        #expect(MovedCopy.shownCount(of: "저자", in: bookAdd, symbols: symbols) >= 1)

        let buttons = MovedCopy.standaloneRanges(of: "Button(", in: section)
        #expect(buttons.count == 1)
        #expect(MovedCopy.standaloneRanges(of: "Button {", in: section).isEmpty)
        let buttonStart = try #require(buttons.first)
        let button = MovedCopy.viewExpression(from: buttonStart.lowerBound, in: section)
        #expect(button.contains("String(localized: .libraryStartDuplicate)"), "Button 식: \(button)")

        #expect(MovedCopy.count(of: ".onSubmit", in: section) == 1)
        let submit = try #require(MovedCopy.block(after: ".onSubmit", in: section))
        #expect(submit.contains("tapStartButton()"), "onSubmit 식: \(submit)")

        // 대조군: 제목이 비면 이동 키나 버튼으로도 POST /books가 가지 않는다.
        let directory = TestDirectory()
        defer { directory.tearDown() }
        let bookAddAPI = FakeBookAddAPI(.success(StartModeFixtures.newBook))
        let harness = FirstBookHarness(
            libraryAPI: FakeLibraryAPI(.success(FirstBookFixtures.noBooks)),
            bookAddAPI: bookAddAPI,
            directory: directory.url
        )
        await harness.model.onAppear()
        try #require(harness.model.showsFirstBookCard)

        harness.model.firstBook.title = ""
        await harness.model.tapStartButton()
        await BookPickerWaiting.settle()

        #expect(bookAddAPI.callCount == 0)
        #expect(harness.sessionStartAPI.callCount == 0)
    }

    @Test(
        "SEO-161 V14 (SET-05 V26) DeleteReasonView: .accountDeleteCancel이 .cancellationAction에 1번(모두 2번, 알림 role: .cancel 1번), .accountDeleteContinue가 safeAreaBar 안 dsPrimary(fullWidth: true), Text(.accountDeleteAfterDeleteBody) 1번 / 알림 제목 .accountDeleteConfirmTitle, 본문 \"되돌릴 수 없어요\", .accountDeleteConfirmDelete role: .destructive"
    )
    func deleteReasonUsesToolbarCancelAndBottomBar() async throws {
        let view = try MovedCopy.code("Chaekmeokja/Features/AccountDelete/DeleteReasonView.swift")
        let cancel = "String(localized: .accountDeleteCancel)"
        let next = "String(localized: .accountDeleteContinue)"

        #expect(MovedCopy.count(of: ".cancellationAction", in: view) == 1)
        let cancelItem = try #require(MovedCopy.block(after: ".cancellationAction", in: view))
        #expect(MovedCopy.count(of: cancel, in: cancelItem) == 1)
        #expect(MovedCopy.count(of: cancel, in: view) == 2)
        #expect(MovedCopy.count(of: "Button(\(cancel), role: .cancel)", in: view) == 1)

        #expect(MovedCopy.count(of: ".safeAreaBar(edge: .bottom)", in: view) == 1)
        let bottomBar = try #require(MovedCopy.block(after: ".safeAreaBar(edge: .bottom)", in: view))
        #expect(MovedCopy.count(of: next, in: bottomBar) == 1)
        #expect(MovedCopy.count(of: ".dsPrimary(fullWidth: true)", in: bottomBar) == 1)
        #expect(MovedCopy.count(of: next, in: view) == 1)

        #expect(MovedCopy.count(of: "Text(.accountDeleteAfterDeleteBody)", in: view) == 1)

        #expect(MovedCopy.count(of: "String(localized: .accountDeleteConfirmTitle)", in: view) == 1)
        #expect(
            MovedCopy.count(of: "Button(String(localized: .accountDeleteConfirmDelete), role: .destructive)", in: view)
                == 1)

        let model = AccountDeleteModel(accountDeleteAPI: FakeAccountDeleteAPI())
        await model.requestDelete()
        #expect(model.isConfirmPresented)
        #expect(model.confirmMessage == "되돌릴 수 없어요")
    }

    @Test(
        "SEO-161 V15 (REV-08 V16) ReviewView에 Text(.reviewEmptyUploadingTitle) 1번, \"올리는 중\"만인 값·글자 0번. 대조군: PhotoStrip( 1번, Text(.reviewDigesting) 1번, 이 세션 큐에 1장 → 띠 마지막 칸 \"2번째 사진, 올리는 중\""
    )
    func reviewUploadingCopy() async throws {
        let source = try MovedCopy.code("Chaekmeokja/Features/Review/ReviewView.swift")
        let symbols = try MovedCopy.symbolValues()
        #expect(MovedCopy.count(of: "Text(.reviewEmptyUploadingTitle)", in: source) == 1)
        let bareUploading =
            CopySupport.literals(in: source).filter { $0.text == "올리는 중" }.count
            + MovedCopy.usedValues(in: source, symbols: symbols).filter { $0 == "올리는 중" }.count
        #expect(bareUploading == 0)
        // 대조군: 소화 안내는 그대로.
        #expect(MovedCopy.count(of: "PhotoStrip(", in: source) == 1)
        #expect(MovedCopy.count(of: "Text(.reviewDigesting)", in: source) == 1)

        // 대조군: 업로드 띠
        let directory = UploadQueueDirectory()
        defer { directory.tearDown() }
        let upload = UploadQueueHarness(directory: directory)
        let meta = try await ReviewQueueSeed.photo(
            upload, sessionId: ReviewFixtures.sessionId, shotOrder: 2, photoId: "ph_q2")
        try #require(await upload.item(meta.key)?.state == .put)
        let harness = ReviewHarness(
            reviewAPI: FakeReviewAPI(
                ReviewFixtures.fresh(
                    [
                        ReviewFixtures.photo(
                            "ph_1", shotOrder: 1, status: .ready, marked: [ReviewFixtures.marked(1, 1)]),
                        ReviewFixtures.photo("ph_q2", shotOrder: 2, status: .registered),
                    ],
                    pollAfterMs: nil
                )),
            upload: upload
        )

        await harness.model.onAppear()

        #expect(harness.model.stripCells.last?.accessibilityLabel == "2번째 사진, 올리는 중")
    }

    @Test(
        "SEO-161 V16 (SET-01 V1) SettingsView·SettingsModel에 \"복습 알림\" 0번(글자와 쓰인 심볼 값), .settingsReminderToggle 1번 이상, Text(.settingsReminderHeader) 1번 / 권한 띠 \"기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요\". 대조군: 앱 전체 문자열 글자와 카탈로그에 \"복습 알림\" 0번, 훑은 글자 100개 넘음"
    )
    func settingsUseTodaySentenceNotificationName() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsView.swift")
        let model = try MovedCopy.code("Chaekmeokja/Features/Settings/SettingsModel.swift")

        #expect(MovedCopy.shownCount(of: "복습 알림", in: view, symbols: symbols) == 0)
        #expect(MovedCopy.shownCount(of: "복습 알림", in: model, symbols: symbols) == 0)
        #expect(MovedCopy.count(of: "String(localized: .settingsReminderToggle)", in: view) >= 1)
        #expect(MovedCopy.count(of: "Text(.settingsReminderHeader)", in: view) == 1)
        // 대조군: 같은 셈이 새 이름은 찾는다.
        #expect(MovedCopy.shownCount(of: "오늘의 문장 알림", in: view, symbols: symbols) >= 2)

        #expect(SettingsModel.permissionBannerText == "기기에서 알림이 꺼져 있어서 오늘의 문장 알림을 보낼 수 없어요")

        var found: [String] = []
        var literalCount = 0
        for file in try MovedCopy.swiftFiles(in: "Chaekmeokja") {
            let literals = CopySupport.literals(in: try MovedCopy.read(file)).map(\.text)
            literalCount += literals.count
            found += literals.filter { $0.contains("복습 알림") }.map { "\(file): \($0)" }
        }
        #expect(found == [])
        #expect(try MovedCopy.catalogKeys(containing: "복습 알림").isEmpty)
        #expect(literalCount > 100)
    }

    @Test(
        "SEO-161 V17 (SEO-155 V6) Features/ 아래 .swift(Push 폴더 빼고) → \"인터넷에 연결되어 있지 않아요\" 글자가 나오는 파일 0개, SignIn 폴더도 0개(SEO-234), ErrorText.offline이 그 글자(카탈로그 error.offline). 대조군: ErrorText.swift는 .errorOffline을 씀"
    )
    func offlineCopyOnlyInErrorText() throws {
        let offline = "인터넷에 연결되어 있지 않아요"
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features")
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var signInHits: [String] = []
        for path in files {
            let source = try MovedCopy.read(path)
            guard source.contains(offline) else { continue }
            if path.hasPrefix("Chaekmeokja/Features/SignIn/") {
                signInHits.append(path)
            } else if !path.hasPrefix("Chaekmeokja/Features/Push/") {
                offenders.append(path)
            }
        }
        #expect(offenders.isEmpty, "글자를 직접 적었다: \(offenders)")
        #expect(signInHits.isEmpty, "SignIn 폴더에 글자를 직접 적었다: \(signInHits)")

        #expect(ErrorText.offline == offline)
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues["error.offline"] == [offline])
        let errorText = try MovedCopy.code("Chaekmeokja/Features/Shared/ErrorText.swift")
        #expect(MovedCopy.count(of: "String(localized: .errorOffline)", in: errorText) == 1)
    }
}
