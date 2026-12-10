import Foundation
import Testing

/// 쓰지 않는 옛 낱말이 남지 않았는지. 옛 낱말 0번은 카탈로그 값과 소스 글자 둘 다에서 본다.
/// 문구 글자 자체는 `CopyCatalogMoveTests` V7이 본다.
@Suite
struct CopyMovedWordingTests {
    private static let features = "Chaekmeokja/Features/"

    @Test(
        "V36 (MY-05 V12) 카탈로그와 앱 문자열 → \"변경 사항 버리기\" 0번, 수정·편집·변경 0번"
    )
    func appWordingUsesFix() throws {
        try Self.expectGone("변경 사항 버리기")
        var banned: [String] = []
        for file in try Self.appFiles() {
            let code = try MovedCopy.code(file)
            for literal in CopySupport.literals(in: code).map(\.text)
            where ["수정", "편집", "변경"].contains(where: { literal.contains($0) }) {
                banned.append("\(file): \(literal)")
            }
        }
        for word in ["수정", "편집", "변경"] {
            banned += try MovedCopy.catalogKeys(containing: word).map { "카탈로그 \($0)" }
        }
        #expect(banned.isEmpty, "수정·편집·변경이 든 문자열: \(banned)")
    }

    @Test(
        "V37 (REV-10 V11) ReviewView → \"직접 쓴 문장 고치기\"·\"고친 글을 버릴까요?\" 0번(글자, 쓰인 심볼 값, 카탈로그)"
    )
    func reviewSheetWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        for old in ["직접 쓴 문장 고치기", "고친 글을 버릴까요?"] {
            #expect(MovedCopy.shownCount(of: old, in: source, symbols: symbols) == 0, "\(old)")
            #expect(try MovedCopy.catalogKeys(containing: old).isEmpty, "\(old)")
        }
    }

    @Test(
        "V38 (REV-14 V6) 심볼 reviewOtherSentences → 값에 \"개\"가 있음, ReviewView에 \"이 페이지의 다른 문장 보기\" 0번(글자, 쓰인 심볼 값)"
    )
    func otherSentencesButtonHasUnit() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Review/ReviewView.swift")
        let values = symbols["reviewOtherSentences"] ?? []
        #expect(!values.isEmpty)
        #expect(values.allSatisfy { $0.contains("개") }, "\(values)")
        #expect(MovedCopy.shownCount(of: "이 페이지의 다른 문장 보기", in: source, symbols: symbols) == 0)
    }

    @Test(
        "V39 (SES-02 V8) \"책에 집중하세요\" → ReadingView(글자, 쓰인 심볼 값)와 카탈로그에 0번"
    )
    func readingHintIsGentle() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Reading/ReadingView.swift")
        #expect(MovedCopy.shownCount(of: "책에 집중하세요", in: source, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "책에 집중하세요").isEmpty)
    }

    @Test(
        "V40 (SES-02 V23) 옛 문구 \"마음에 든 문장에 표시했다면\" → ReadingView와 카탈로그에 0번"
    )
    func readingTipCopy() throws {
        let symbols = try MovedCopy.symbolValues()
        let source = try MovedCopy.code(Self.features + "Reading/ReadingView.swift")
        #expect(MovedCopy.shownCount(of: "마음에 든 문장에 표시했다면", in: source, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "마음에 든 문장에 표시했다면").isEmpty)
    }

    @Test(
        "V41 (MY-05 V10) HighlightDetailView → \"직접 고치기\" 0번(글자, 쓰인 심볼 값, 카탈로그)"
    )
    func editTextLivesInMenuAndSheetTitle() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.read(Self.features + "HighlightDetail/HighlightDetailView.swift")
        #expect(MovedCopy.shownCount(of: "직접 고치기", in: view, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "직접 고치기").isEmpty)
    }

    @Test(
        "V43 (LIB-09 V5) LibraryModel(글자, 쓰인 심볼 값)·ComponentGallery·LibraryModelTests·카탈로그 → \"장 남음\" 0번"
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
    }

    @Test(
        "V44 (IOS-17 V20) 심볼 launchUpdateMessage·accountDeleteWarningBody·reviewDeletePhotoBody·agreementHeader·settingsLogoutFooter → 값이 있고 마침표로 끝나지 않음"
    )
    func viewSentencesWithoutTrailingPeriod() throws {
        let symbols = try MovedCopy.symbolValues()
        let cases: [(path: String, symbol: String)] = [
            ("Launch/UpdateRequiredView.swift", "launchUpdateMessage"),
            ("AccountDelete/DeleteReasonView.swift", "accountDeleteWarningBody"),
            ("Review/ReviewView.swift", "reviewDeletePhotoBody"),
            ("Agreement/AgreementView.swift", "agreementHeader"),
            ("Settings/SettingsView.swift", "settingsLogoutFooter"),
        ]
        for item in cases {
            let values = symbols[item.symbol] ?? []
            #expect(!values.isEmpty, "\(item.symbol)")
            #expect(values.allSatisfy { !$0.hasSuffix(".") }, "\(item.symbol): \(values)")
        }
    }

    @Test(
        "V45 (REV-04 V4) 앱 타깃 소스(주석 포함)와 카탈로그 → \"다시 잇기\" 0번"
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
    }

    @Test(
        "V47 (ACT-02 V9) 앱·DesignSystem 문자열과 카탈로그 → \"넘기기\" 0번"
    )
    func skipWording() throws {
        let literals = try Self.scopeLiterals()
        try #require(!literals.isEmpty)
        #expect(literals.filter { $0.literal == "넘기기" }.isEmpty)
        #expect(try MovedCopy.catalogKeys(containing: "넘기기").isEmpty)
    }

    @Test(
        "V49 (SES-01 V11) BookPickerSheet → \"새 책 추가\" 0번(글자, 쓰인 심볼 값, 카탈로그)"
    )
    func bookPickerAddWording() throws {
        let symbols = try MovedCopy.symbolValues()
        let picker = try MovedCopy.code(Self.features + "BookPicker/BookPickerSheet.swift")
        #expect(MovedCopy.shownCount(of: "새 책 추가", in: picker, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "새 책 추가").isEmpty)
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

    /// `Chaekmeokja/` 아래 `.swift`(`DebugOnly/`는 Release에 들지 않는 가짜라 뺀다).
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
