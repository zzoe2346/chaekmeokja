import Foundation
import Testing

/// 화면 문구를 카탈로그로 옮기며 지운 옛 낱말 테스트(SEO-161). 옛 낱말 0번은 카탈로그 값과 소스 글자 둘 다에서 보고,
/// 남은 낱말은 생성 심볼로 센다. 문구 글자 자체는 SEO-161 V7이 본다.
@Suite
struct CopyMovedWordingTests {
    private static let features = "Chaekmeokja/Features/"

    @Test(
        "SEO-161 V36 (MY-05 V12) \"변경 사항 버리기\"가 카탈로그와 앱 문자열에 0번, 값이 \"고친 내용 버리기\"·\"고친 내용을 버릴까요?\"인 심볼이 앱 소스에 4번 이상씩, 카탈로그 값과 앱 문자열에 수정·편집·변경 0번. 대조군: 값이 \"쪽수 고치기\"인 심볼 1번 이상"
    )
    func appWordingUsesFix() throws {
        let symbols = try MovedCopy.symbolValues()
        try Self.expectGone("변경 사항 버리기")
        var discard = 0
        var discardConfirm = 0
        var pageFix = 0
        var banned: [String] = []
        for file in try Self.appFiles() {
            let code = try MovedCopy.code(file)
            let values = MovedCopy.usedValues(in: code, symbols: symbols)
            discard += values.filter { $0 == "고친 내용 버리기" }.count
            discardConfirm += values.filter { $0 == "고친 내용을 버릴까요?" }.count
            pageFix += values.filter { $0 == "쪽수 고치기" }.count
            for literal in CopySupport.literals(in: code).map(\.text)
            where ["수정", "편집", "변경"].contains(where: { literal.contains($0) }) {
                banned.append("\(file): \(literal)")
            }
        }
        for word in ["수정", "편집", "변경"] {
            banned += try MovedCopy.catalogKeys(containing: word).map { "카탈로그 \($0)" }
        }
        #expect(discard >= 4)
        #expect(discardConfirm >= 4)
        #expect(banned.isEmpty, "수정·편집·변경이 든 문자열: \(banned)")
        #expect(pageFix >= 1)
    }

    @Test(
        "SEO-161 V37 (REV-10 V11) ReviewView에 \"직접 쓴 문장 고치기\"·\"고친 글을 버릴까요?\" 0번(글자, 쓰인 심볼 값, 카탈로그), .reviewEditTitle 1번 이상, .reviewDiscardTitle 1번. 대조군: .reviewTagManual 1번 이상"
    )
    func reviewSheetWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        for old in ["직접 쓴 문장 고치기", "고친 글을 버릴까요?"] {
            #expect(MovedCopy.shownCount(of: old, in: source, symbols: symbols) == 0, "\(old)")
            #expect(try MovedCopy.catalogKeys(containing: old).isEmpty, "\(old)")
        }
        #expect(MovedCopy.count(of: "String(localized: .reviewEditTitle)", in: source) >= 1)
        #expect(MovedCopy.count(of: "String(localized: .reviewDiscardTitle)", in: source) == 1)
        #expect(MovedCopy.count(of: "String(localized: .reviewTagManual)", in: source) >= 1)
    }

    @Test(
        "SEO-161 V38 (REV-14 V6) ReviewView에 .reviewOtherSentences( 1번이고 그 값에 \"개\"가 있음, \"이 페이지의 다른 문장 보기\" 0번(글자, 쓰인 심볼 값)"
    )
    func otherSentencesButtonHasUnit() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        #expect(MovedCopy.count(of: "String(localized: .reviewOtherSentences(", in: source) == 1)
        let values = symbols["reviewOtherSentences"] ?? []
        #expect(!values.isEmpty)
        #expect(values.allSatisfy { $0.contains("개") }, "\(values)")
        #expect(MovedCopy.shownCount(of: "이 페이지의 다른 문장 보기", in: source, symbols: symbols) == 0)
    }

    @Test(
        "SEO-161 V39 (SES-02 V8) ReadingView에 Text(.readingTipFocus) 1번, \"책에 집중하세요\"가 ReadingView(글자, 쓰인 심볼 값)와 카탈로그에 0번"
    )
    func readingHintIsGentle() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Reading/ReadingView.swift")
        #expect(MovedCopy.count(of: "Text(.readingTipFocus)", in: source) == 1)
        #expect(MovedCopy.shownCount(of: "책에 집중하세요", in: source, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "책에 집중하세요").isEmpty)
    }

    @Test(
        "SEO-161 V40 (SES-02 V23) ReadingView에 Text(.readingTipCapture)·Text(.readingTipAfter)·Text(.readingTipFocus) 1번씩. 대조군: 옛 문구 \"마음에 든 문장에 표시했다면\"이 ReadingView와 카탈로그에 0번"
    )
    func readingTipCopy() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Reading/ReadingView.swift")
        for text in ["Text(.readingTipCapture)", "Text(.readingTipAfter)", "Text(.readingTipFocus)"] {
            #expect(MovedCopy.count(of: text, in: source) == 1, "\(text)")
        }
        #expect(MovedCopy.shownCount(of: "마음에 든 문장에 표시했다면", in: source, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "마음에 든 문장에 표시했다면").isEmpty)
    }

    @Test(
        "SEO-161 V41 (MY-05 V10) HighlightDetailView에 Button(String(localized: .highlightEditText) 1번, \"직접 고치기\" 0번(글자, 쓰인 심볼 값, 카탈로그) / HighlightEditSheet에 navigationTitle(String(localized: .highlightEditText)) 1번"
    )
    func editTextLivesInMenuAndSheetTitle() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.read(Self.features + "HighlightDetail/HighlightDetailView.swift")
        #expect(MovedCopy.count(of: "Button(String(localized: .highlightEditText)", in: view) == 1)
        #expect(MovedCopy.shownCount(of: "직접 고치기", in: view, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "직접 고치기").isEmpty)
        let sheet = try MovedCopy.read(Self.features + "HighlightDetail/HighlightEditSheet.swift")
        #expect(MovedCopy.count(of: "navigationTitle(String(localized: .highlightEditText))", in: sheet) == 1)
    }

    @Test(
        "SEO-161 V42 (IOS-17 V9) LaunchFailedView에 .launchFailedTitle·Text(.launchFailedMessage)·.launchFailedRetry 1번씩, \"인터넷에 연결되어 있지 않아요\" 0번(글자, 쓰인 심볼 값). 대조군: 같은 셈이 ErrorText.swift에서는 1번 이상"
    )
    func launchFailedCopyDoesNotBlameInternet() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Launch/LaunchFailedView.swift")
        for text in [
            "String(localized: .launchFailedTitle)", "Text(.launchFailedMessage)",
            "String(localized: .launchFailedRetry)",
        ] {
            #expect(MovedCopy.count(of: text, in: source) == 1, "\(text)")
        }
        #expect(MovedCopy.shownCount(of: "인터넷에 연결되어 있지 않아요", in: source, symbols: symbols) == 0)
        let errorText = try MovedCopy.code(Self.features + "Shared/ErrorText.swift")
        #expect(MovedCopy.shownCount(of: "인터넷에 연결되어 있지 않아요", in: errorText, symbols: symbols) >= 1)
    }

    @Test(
        "SEO-161 V43 (LIB-09 V5) LibraryModel(글자, 쓰인 심볼 값)·ComponentGallery·LibraryModelTests·카탈로그에 \"장 남음\" 0번. ComponentGallery에 \"1장 보기\" 1번 이상, LibraryModel에 .libraryPendingRemaining(·.libraryPendingFinishOnly 1번씩"
    )
    func oldChipCopyIsGone() throws {
        let symbols = try MovedCopy.symbolValues()
        let model = try MovedCopy.code(Self.features + "Library/LibraryModel.swift")
        let gallery = try MovedCopy.read("Packages/DesignSystem/Sources/DesignSystem/Gallery/ComponentGallery.swift")
        let modelTests = try MovedCopy.read("ChaekmeokjaTests/LibraryModelTests.swift")

        #expect(MovedCopy.shownCount(of: "장 남음", in: model, symbols: symbols) == 0)
        #expect(MovedCopy.count(of: "장 남음", in: gallery) == 0)
        #expect(MovedCopy.count(of: "장 남음", in: modelTests) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "장 남음").isEmpty)

        #expect(MovedCopy.count(of: "1장 보기", in: gallery) >= 1)
        #expect(MovedCopy.count(of: "String(localized: .libraryPendingRemaining(", in: model) == 1)
        #expect(MovedCopy.count(of: "String(localized: .libraryPendingFinishOnly)", in: model) == 1)
    }

    @Test(
        "SEO-161 V44 (IOS-17 V20) 뷰 문구 전문 Text(.launchUpdateMessage)·Text(.accountDeleteWarningBody)·Text(.reviewDeletePhotoBody) 2번·Text(.agreementHeader)·Text(.actionDetailDeleteBody)·Text(.settingsLogoutFooter)가 제 뷰에 있고, 그 키 값들이 마침표로 끝나지 않음"
    )
    func viewSentencesWithoutTrailingPeriod() throws {
        let symbols = try MovedCopy.symbolValues()
        let cases: [(path: String, symbol: String, count: Int)] = [
            ("Launch/UpdateRequiredView.swift", "launchUpdateMessage", 1),
            ("AccountDelete/DeleteReasonView.swift", "accountDeleteWarningBody", 1),
            ("Review/ReviewView.swift", "reviewDeletePhotoBody", 2),
            ("Agreement/AgreementView.swift", "agreementHeader", 1),
            ("ActionDetail/ActionDetailView.swift", "actionDetailDeleteBody", 1),
            ("Settings/SettingsView.swift", "settingsLogoutFooter", 1),
        ]
        for item in cases {
            let source = try MovedCopy.code(Self.features + item.path)
            #expect(MovedCopy.count(of: "Text(.\(item.symbol))", in: source) == item.count, "\(item.path)")
            let values = symbols[item.symbol] ?? []
            #expect(!values.isEmpty, "\(item.symbol)")
            #expect(values.allSatisfy { !$0.hasSuffix(".") }, "\(item.symbol): \(values)")
        }
    }

    @Test(
        "SEO-161 V45 (REV-04 V4) 앱 타깃 소스(주석 포함)와 카탈로그에 \"다시 잇기\" 0번. ReviewView에 Label(String(localized: .reviewMerge), systemImage: \"link\") 1번"
    )
    func joinLabelIsBundle() throws {
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja")
        try #require(!files.isEmpty)
        var offenders: [String] = []
        for file in files {
            let source = try MovedCopy.read(file)
            if source.contains("다시 잇기") { offenders.append(file) }
        }
        #expect(offenders.isEmpty, "다시 잇기가 남은 파일: \(offenders)")
        #expect(try MovedCopy.catalogKeys(containing: "다시 잇기").isEmpty)

        let review = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        #expect(
            MovedCopy.count(of: "Label(String(localized: .reviewMerge), systemImage: \"link\")", in: review) == 1)
    }

    @Test(
        "SEO-161 V46 (REV-04 V6) ReviewView의 bundleRow 본문에 Label(String(localized: .reviewSplit), systemImage: \"scissors\") 1번, Text(.reviewSplit) 0번. 대조군: 같은 본문에 .scaleEffect(isSelected ? 1 : 0.6) 1번, dashed 1번 이상"
    )
    func cutCapsuleHasScissors() throws {
        let review = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        let bundle = try #require(MovedCopy.block(after: "func bundleRow(", in: review), "bundleRow 본문 없음")
        #expect(
            MovedCopy.count(of: "Label(String(localized: .reviewSplit), systemImage: \"scissors\")", in: bundle) == 1)
        #expect(MovedCopy.count(of: "Text(.reviewSplit)", in: bundle) == 0)
        #expect(MovedCopy.count(of: ".scaleEffect(isSelected ? 1 : 0.6)", in: bundle) == 1)
        #expect(MovedCopy.count(of: "dashed", in: bundle) >= 1)
    }

    @Test(
        "SEO-161 V47 (ACT-02 V9) ActionSuggestView에 Button(String(localized: .actionSuggestSkip)) 2번, 앱·DesignSystem 문자열과 카탈로그에 \"넘기기\" 0번. 대조군: 되짚어 보기 건너뛰기 kind: .unreadable 1번"
    )
    func skipWording() throws {
        let suggest = try MovedCopy.code(Self.features + "ActionSuggest/ActionSuggestView.swift")
        #expect(MovedCopy.count(of: "Button(String(localized: .actionSuggestSkip))", in: suggest) == 2)
        let literals = try Self.scopeLiterals()
        try #require(!literals.isEmpty)
        #expect(literals.filter { $0.literal == "넘기기" }.isEmpty)
        #expect(try MovedCopy.catalogKeys(containing: "넘기기").isEmpty)
        let review = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        #expect(MovedCopy.count(of: "kind: .unreadable", in: review) == 1)
    }

    @Test(
        "SEO-161 V48 (MY-09 V2) ActionListView 밀어서 지우기 Label(String(localized: .actionListDelete), systemImage: \"trash\") 1번, \"삭제\" 0번(글자, 쓰인 심볼 값)"
    )
    func actionListSwipeWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Actions/ActionListView.swift")
        #expect(
            MovedCopy.count(of: "Label(String(localized: .actionListDelete), systemImage: \"trash\")", in: source) == 1)
        #expect(MovedCopy.shownCount(of: "삭제", in: source, symbols: symbols) == 0)
    }

    @Test(
        "SEO-161 V49 (SES-01 V11) BookPickerSheet에 Label(String(localized: .bookPickerAddBook), systemImage: \"plus\") 1번, \"새 책 추가\" 0번(글자, 쓰인 심볼 값, 카탈로그). 대조군: BookAddView에 navigationTitle(String(localized: .libraryBookAddTitle)) 1번"
    )
    func bookPickerAddWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let picker = try MovedCopy.code(Self.features + "BookPicker/BookPickerSheet.swift")
        #expect(
            MovedCopy.count(of: "Label(String(localized: .bookPickerAddBook), systemImage: \"plus\")", in: picker) == 1)
        #expect(MovedCopy.shownCount(of: "새 책 추가", in: picker, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "새 책 추가").isEmpty)
        let bookAdd = try MovedCopy.code(Self.features + "Library/BookAddView.swift")
        #expect(MovedCopy.count(of: "navigationTitle(String(localized: .libraryBookAddTitle))", in: bookAdd) == 1)
    }

    @Test(
        "SEO-161 V50 (SET-05 V1) SettingsView에 Button(String(localized: .settingsDeleteAccount) 1번, DeleteReasonView 제목 .accountDeleteTitle, 마지막 확인 Button(String(localized: .accountDeleteConfirmDelete), role: .destructive) 1번, 두 파일에 \"삭제\" 0번(글자, 쓰인 심볼 값). 대조군: .accountDeleteConfirmTitle 1번"
    )
    func accountDeleteWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let settings = try MovedCopy.code(Self.features + "Settings/SettingsView.swift")
        #expect(MovedCopy.count(of: "Button(String(localized: .settingsDeleteAccount)", in: settings) == 1)
        #expect(MovedCopy.shownCount(of: "삭제", in: settings, symbols: symbols) == 0)

        let deleteReason = try MovedCopy.code(Self.features + "AccountDelete/DeleteReasonView.swift")
        #expect(MovedCopy.count(of: "navigationTitle(String(localized: .accountDeleteTitle))", in: deleteReason) == 1)
        #expect(
            MovedCopy.count(
                of: "Button(String(localized: .accountDeleteConfirmDelete), role: .destructive)", in: deleteReason) == 1
        )
        #expect(MovedCopy.shownCount(of: "삭제", in: deleteReason, symbols: symbols) == 0)
        #expect(MovedCopy.count(of: "String(localized: .accountDeleteConfirmTitle)", in: deleteReason) == 1)
    }

    @Test(
        "SEO-161 V51 (SET-05 V3) 앱과 DesignSystem 소스의 주석 밖 문자열과 카탈로그 값에 \"삭제\" 0번. 대조군: 같은 셈이 카탈로그의 \"지우기\"는 1번 이상, 훑은 글자 100개 넘음"
    )
    func noDeleteWordInStrings() throws {
        let literals = try Self.scopeLiterals()
        #expect(literals.count > 100)
        let offenders = literals.filter { $0.literal.contains("삭제") }.map { "\($0.file): \($0.literal)" }
        #expect(offenders.isEmpty, "삭제가 든 문자열: \(offenders)")
        #expect(try MovedCopy.catalogKeys(containing: "삭제").isEmpty)
        #expect(try MovedCopy.catalogKeys(containing: "지우기").count >= 1)
    }

    @Test(
        "SEO-161 V52 판정 도우미 대조군 → shownCount가 Button(\"삭제\")의 글자와 Text(.accountDeleteConfirmDelete)의 값 \"지우기\"를 1번씩 셈, 주석과 모르는 .심볼은 세지 않음, catalogKeys(\"지우기\")에 accountDelete.confirmDelete가 있음"
    )
    func helperControls() throws {
        let symbols = try MovedCopy.symbolValues()
        #expect(MovedCopy.shownCount(of: "삭제", in: #"Button("삭제") {}"#, symbols: symbols) == 1)
        #expect(MovedCopy.shownCount(of: "지우기", in: "Text(.accountDeleteConfirmDelete)", symbols: symbols) == 1)
        #expect(MovedCopy.shownCount(of: "삭제", in: "// \"삭제\"\nText(.fakeNotAKey)", symbols: symbols) == 0)
        #expect(MovedCopy.symbol(for: "launch.failed.title") == "launchFailedTitle")
        #expect(try MovedCopy.catalogKeys(containing: "지우기").contains("accountDelete.confirmDelete"))
    }

    // MARK: - 도우미

    /// `Chaekmeokja/` 아래 `.swift`(`DebugOnly/`는 Release에 들지 않는 가짜라 뺀다, SEO-134).
    private static func appFiles() throws -> [String] {
        try MovedCopy.swiftFiles(in: "Chaekmeokja").filter { !$0.hasPrefix("Chaekmeokja/DebugOnly/") }
    }

    /// 앱 문자열 글자와 카탈로그 값 어디에도 `text`가 없다.
    private static func expectGone(_ text: String) throws {
        #expect(try MovedCopy.catalogKeys(containing: text).isEmpty, "카탈로그: \(text)")
        for file in try appFiles() {
            let literals = CopySupport.literals(in: try MovedCopy.read(file)).map(\.text)
            #expect(!literals.contains { $0.contains(text) }, "\(file): \(text)")
        }
    }

    /// 앱(`DebugOnly/` 빼고)과 `Packages/DesignSystem/Sources`의 주석 밖 문자열 글자.
    private static func scopeLiterals() throws -> [(file: String, literal: String)] {
        let files = try appFiles() + MovedCopy.swiftFiles(in: "Packages/DesignSystem/Sources")
        var result: [(file: String, literal: String)] = []
        for file in files {
            for literal in CopySupport.literals(in: try MovedCopy.read(file)) {
                result.append((file: file, literal: literal.text))
            }
        }
        return result
    }
}
