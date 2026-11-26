import Foundation
import Testing

/// 화면 문구를 카탈로그로 옮기며 지운 옛 소스 테스트(SEO-161) 가운데 구조 판정이 섞인 것.
/// 글자 대신 생성 심볼(`String(localized: .키)`, `Text(.키)`)을 센다. 문구 글자 자체는 SEO-161 V7이 본다.
@Suite
struct CopyMovedSourceTests {
    private static let features = "Chaekmeokja/Features/"

    @Test(
        "SEO-161 V18 (MY-05 V8) BookEditSheet에 safeAreaInset·.dsPrimary() 0번, .confirmationAction 1번 / 세 고치기 시트 각각 interactiveDismissDisabled 1줄이고 그 줄에 ||, 취소(…EditCancel) 툴바 항목에 .disabled( 1번. 대조군: HighlightEditSheet에 .confirmationAction 1번"
    )
    func editSheetsShareFrame() throws {
        let sheets = [
            ("HighlightDetail/HighlightEditSheet.swift", "highlightEditCancel"),
            ("BookDetail/BookEditSheet.swift", "bookDetailEditCancel"),
            ("ActionDetail/ActionDetailEditSheet.swift", "actionDetailEditCancel"),
        ]
        let book = try MovedCopy.read(Self.features + "BookDetail/BookEditSheet.swift")
        #expect(MovedCopy.count(of: "safeAreaInset", in: book) == 0)
        #expect(MovedCopy.count(of: ".dsPrimary()", in: book) == 0)
        #expect(MovedCopy.count(of: ".confirmationAction", in: book) == 1)

        // 대조군: 같은 셈이 문장 시트의 저장 자리는 찾는다.
        let highlight = try MovedCopy.read(Self.features + "HighlightDetail/HighlightEditSheet.swift")
        #expect(MovedCopy.count(of: ".confirmationAction", in: highlight) == 1)

        for (path, cancelSymbol) in sheets {
            let source = try MovedCopy.read(Self.features + path)
            let dismissLines = source.components(separatedBy: .newlines)
                .filter { $0.contains("interactiveDismissDisabled") }
            #expect(dismissLines.count == 1, "\(path): \(dismissLines)")
            #expect(dismissLines.allSatisfy { $0.contains("||") }, "\(path): \(dismissLines)")

            let cancelItem = Self.toolbarItem(around: "Button(String(localized: .\(cancelSymbol))", in: source)
            #expect(cancelItem != nil, "\(path): 취소 버튼을 찾지 못했다")
            #expect(MovedCopy.count(of: ".disabled(", in: cancelItem ?? "") == 1, "\(path): 취소 툴바 항목")
        }
    }

    @Test(
        "SEO-161 V19 (MY-08 V6) ActionDetailView에 \"탭해서 고치기\"(글자, 쓰인 심볼 값)·onTapGesture 0번, .actionDetailEdit·.actionDetailDelete 버튼과 더 보기 메뉴 1번씩 / ActionDetailEditSheet에 제목 .actionDetailEdit, 버리기 확인, 저장 자리 1번씩. 대조군: 지우기 확인 알림 1번"
    )
    func actionDetailUsesMenuAndSheet() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.read(Self.features + "ActionDetail/ActionDetailView.swift")

        #expect(MovedCopy.shownCount(of: "탭해서 고치기", in: view, symbols: symbols) == 0)
        #expect(try MovedCopy.catalogKeys(containing: "탭해서 고치기").isEmpty)
        #expect(MovedCopy.count(of: "onTapGesture", in: view) == 0)
        #expect(MovedCopy.count(of: "Button(String(localized: .actionDetailEdit),", in: view) == 1)
        #expect(MovedCopy.count(of: "Button(String(localized: .actionDetailDelete),", in: view) == 1)
        #expect(
            MovedCopy.count(of: "Menu(String(localized: .actionDetailMore), systemImage: \"ellipsis\")", in: view) == 1)

        // 대조군: 같은 셈이 지우기 확인 알림은 찾는다.
        #expect(MovedCopy.count(of: ".alert(String(localized: .actionDetailDeleteTitle)", in: view) == 1)

        let sheet = try MovedCopy.read(Self.features + "ActionDetail/ActionDetailEditSheet.swift")
        #expect(MovedCopy.count(of: "navigationTitle(String(localized: .actionDetailEdit))", in: sheet) == 1)
        #expect(MovedCopy.count(of: "String(localized: .actionDetailDiscardTitle)", in: sheet) == 1)
        #expect(MovedCopy.count(of: ".confirmationAction", in: sheet) == 1)
    }

    @Test(
        "SEO-161 V20 (MY-08 V6) 더 보기 메뉴 안에서 .actionDetailEdit가 .actionDetailDelete보다 위, 고치기 버튼 식은 startEditing() / 고치기 시트는 model.isEditing에 묶이고 닫히면 cancelEditing(), 내용은 ActionDetailEditSheet(model: model). 대조군: 지우기 버튼 식은 isConfirmingDelete = true"
    )
    func menuAndSheetAreWired() throws {
        let view = try MovedCopy.code(Self.features + "ActionDetail/ActionDetailView.swift")
        let editButton = "Button(String(localized: .actionDetailEdit),"
        let deleteButton = "Button(String(localized: .actionDetailDelete),"

        let menu = try #require(
            MovedCopy.block(
                after: "Menu(String(localized: .actionDetailMore), systemImage: \"ellipsis\")", in: view),
            "더 보기 메뉴 블록을 찾지 못했다")
        let edit = try #require(menu.range(of: editButton), "메뉴 안에 고치기가 없다")
        let delete = try #require(menu.range(of: deleteButton), "메뉴 안에 지우기가 없다")
        #expect(edit.lowerBound < delete.lowerBound)

        let editButtons = Self.buttonExpressions(starting: editButton, in: view)
        #expect(editButtons.count == 1, "고치기 버튼: \(editButtons)")
        #expect(editButtons.allSatisfy { $0.contains("startEditing()") }, "고치기 버튼: \(editButtons)")

        let sheets = Self.sheets(in: view).filter { $0.content.contains("ActionDetailEditSheet(") }
        #expect(sheets.count == 1, "ActionDetailEditSheet를 여는 .sheet( 수: \(sheets.count)")
        if let sheet = sheets.first {
            #expect(sheet.arguments.contains("model.isEditing"), "시트 인자: \(sheet.arguments)")
            let setter = sheet.arguments.range(of: "set:").map { String(sheet.arguments[$0.upperBound...]) }
            #expect(setter?.contains("cancelEditing()") == true, "시트 바인딩 set 쪽: \(setter ?? "없음")")
            #expect(
                sheet.content.trimmingCharacters(in: .whitespacesAndNewlines) == "ActionDetailEditSheet(model: model)",
                "시트 내용: \(sheet.content)")
        }

        // 대조군: 같은 셈이 지우기 버튼의 확인 알림 연결은 찾는다.
        let deleteButtons = Self.buttonExpressions(starting: deleteButton, in: view)
        #expect(deleteButtons.count == 1, "지우기 버튼: \(deleteButtons)")
        #expect(
            deleteButtons.allSatisfy { $0.contains("isConfirmingDelete = true") }, "지우기 버튼: \(deleteButtons)")
    }

    @Test(
        "SEO-161 V21 (MY-09 V16) ActionListView에 AccessibilityNotification.Announcement 1번 이상, accessibilityVoiceOverEnabled 1번 이상, Button(String(localized: .actionListClose), systemImage: \"xmark\") 1번"
    )
    func listViewAnnouncesAndClosesBanner() throws {
        let view = try MovedCopy.read(Self.features + "Actions/ActionListView.swift")
        #expect(MovedCopy.count(of: "AccessibilityNotification.Announcement", in: view) >= 1)
        #expect(MovedCopy.count(of: "accessibilityVoiceOverEnabled", in: view) >= 1)
        #expect(
            MovedCopy.count(of: "Button(String(localized: .actionListClose), systemImage: \"xmark\")", in: view) == 1)
    }

    @Test(
        "SEO-161 V22 (AUTH-04 V15) AgreementView(주석 줄 뺌): Button(String(localized: .agreementCancel)) 1번, .cancellationAction 1번, NavigationStack 1번, 알림 제목 .agreementUploadingTitle 1번. 대조군: V23이 세는 심볼 수 그대로"
    )
    func agreementHasCancel() throws {
        let view = try MovedCopy.code(Self.features + "Agreement/AgreementView.swift")
        for text in [
            "Button(String(localized: .agreementCancel))", ".cancellationAction", "NavigationStack",
            "String(localized: .agreementUploadingTitle)",
        ] {
            #expect(MovedCopy.count(of: text, in: view) == 1, "\(text)")
        }
        for text in Self.agreementOnce {
            #expect(MovedCopy.count(of: text, in: view) == 1, "\(text)")
        }
        #expect(MovedCopy.count(of: "Text(.agreementRequired)", in: view) == 2)
        #expect(MovedCopy.count(of: "viewButton(action: model.", in: view) == 2)
    }

    @Test(
        "SEO-161 V23 (AUTH-04 V17) AgreementView(주석 줄 뺌): 안내, 모두 동의해요, 이용약관·개인정보 처리방침 줄 심볼 각 1번, .agreementRequired 2번, 보기 접근성 이름 둘 각 1번, viewButton(action: model. 2번, toggleAll() 1번, DSCheckMark( 1번 / \"만 14세\"·\"AI 처리\"(글자, 쓰인 심볼 값)·Anthropic·Voyage·openAIProcessing·viewSlotPlaceholder 0번 / AgreementModel에 ageConfirmed·aiAgreed·openAIProcessing 0번, URLOpening에 privacyAIURL 0번. 대조군: AgreementModel에 func openTerms·func openPrivacy 1번씩"
    )
    func agreementHasTwoChecks() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.features + "Agreement/AgreementView.swift")
        for text in Self.agreementOnce {
            #expect(MovedCopy.count(of: text, in: view) == 1, "\(text)")
        }
        #expect(MovedCopy.count(of: "Text(.agreementRequired)", in: view) == 2)
        #expect(MovedCopy.count(of: "viewButton(action: model.", in: view) == 2)

        for text in ["만 14세", "AI 처리"] {
            #expect(MovedCopy.shownCount(of: text, in: view, symbols: symbols) == 0, "\(text)")
        }
        for text in ["Anthropic", "Voyage", "openAIProcessing", "viewSlotPlaceholder"] {
            #expect(MovedCopy.count(of: text, in: view) == 0, "\(text)")
        }
        // 대조군: 같은 셈이 남은 동의 줄의 값은 찾는다.
        #expect(MovedCopy.shownCount(of: "이용약관에 동의해요", in: view, symbols: symbols) == 1)

        let model = try MovedCopy.read("Chaekmeokja/Features/Agreement/AgreementModel.swift")
        for text in ["ageConfirmed", "aiAgreed", "openAIProcessing"] {
            #expect(MovedCopy.count(of: text, in: model) == 0, "\(text)")
        }
        let links = try MovedCopy.read("Chaekmeokja/App/URLOpening.swift")
        #expect(MovedCopy.count(of: "privacyAIURL", in: links) == 0)
        #expect(MovedCopy.count(of: "func openTerms", in: model) == 1)
        #expect(MovedCopy.count(of: "func openPrivacy", in: model) == 1)
    }

    @Test(
        "SEO-161 V24 (IOS-27 V17) Features 소스의 Button(role: .close) 9번, 그 줄부터 3줄 안에 값이 \"닫기\"인 .accessibilityLabel(String(localized: …))가 없는 곳 0번 / BookAddView에 systemImage: \"xmark\" 버튼 0번. 대조군: CaptureView에 .accessibilityLabel(String(localized: .captureClose)) 1번"
    )
    func closeButtonsHaveLabel() throws {
        let symbols = try MovedCopy.symbolValues()
        let files = try MovedCopy.swiftFiles(in: "Chaekmeokja/Features")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")
        let result = try MovedCopy.unlabeledCloseButtons(in: files, symbols: symbols)
        #expect(result.closeCount == 9)
        #expect(result.unlabeled.isEmpty, "이름 없는 닫기 버튼: \(result.unlabeled)")

        let bookAdd = try MovedCopy.code(Self.features + "Library/BookAddView.swift")
        #expect(MovedCopy.count(of: "systemImage: \"xmark\"", in: bookAdd) == 0)

        // 대조군: 같은 셈이 촬영 화면의 닫기 이름을 찾는다.
        let capture = try MovedCopy.code(Self.features + "Capture/CaptureView.swift")
        #expect(MovedCopy.count(of: ".accessibilityLabel(String(localized: .captureClose))", in: capture) == 1)
    }

    @Test(
        "SEO-161 V25 (IOS-30 V6) LibraryView에 Label(String(localized: .libraryGuide), systemImage: \"questionmark.circle\") 1번, .symbolEffect(.bounce, …guideHintCount) 1번, Button(String(localized: .librarySettings), systemImage: \"gearshape\") 1번, 가이드가 설정보다 앞. 닫기 버튼 9번 모두 이름 \"닫기\". 대조군: GuideSheet에 .accessibilityLabel(String(localized: .guideClose)) 1번, 값이 \"닫기\"가 아닌 이름은 거름"
    )
    func questionButtonAndCloseButtons() throws {
        let library = try MovedCopy.code(Self.features + "Library/LibraryView.swift")
        let guideLabel = "Label(String(localized: .libraryGuide), systemImage: \"questionmark.circle\")"
        let settingsButton = "Button(String(localized: .librarySettings), systemImage: \"gearshape\")"

        #expect(MovedCopy.count(of: guideLabel, in: library) == 1)
        #expect(
            MovedCopy.count(
                of: ".symbolEffect(.bounce, options: .repeat(2), value: model.guideHintCount)", in: library) == 1)
        #expect(MovedCopy.count(of: settingsButton, in: library) == 1)
        let guideAt = try #require(library.range(of: guideLabel)).lowerBound
        let settingsAt = try #require(library.range(of: settingsButton)).lowerBound
        #expect(guideAt < settingsAt)

        let symbols = try MovedCopy.symbolValues()
        let result = try MovedCopy.unlabeledCloseButtons(
            in: try MovedCopy.swiftFiles(in: "Chaekmeokja/Features"), symbols: symbols)
        #expect(result.closeCount == 9)
        #expect(result.unlabeled.isEmpty, "이름 없는 닫기 버튼: \(result.unlabeled)")

        let guide = try MovedCopy.code(Self.features + "Guide/GuideSheet.swift")
        #expect(MovedCopy.count(of: ".accessibilityLabel(String(localized: .guideClose))", in: guide) == 1)
        // 대조군: 이름 값 찾기가 "닫기"와 다른 값을 가린다.
        #expect(
            MovedCopy.labelValues(in: ".accessibilityLabel(String(localized: .guideClose))", symbols: symbols) == ["닫기"]
        )
        #expect(
            !MovedCopy.labelValues(in: ".accessibilityLabel(String(localized: .librarySettings))", symbols: symbols)
                .contains("닫기"))
    }

    @Test(
        "SEO-161 V26 (SEO-156 V7) 카탈로그 모든 값과 남은 예외 목록 글자 → 습니다·십시오 없음, 중앙점 없음, 느낌표 없음, \"확인\"만인 값 없음"
    )
    func everyCopyFollowsRules() throws {
        let catalog = try CopySupport.loadCatalog()
        #expect(catalog.koValues.count > 300, "키 \(catalog.koValues.count)개")

        var broken: [String] = []
        for key in catalog.koValues.keys.sorted() {
            for value in catalog.koValues[key] ?? [] {
                let rules = CopySupport.copyRuleViolations(value)
                if !rules.isEmpty { broken.append("\(key) \(rules): \(value)") }
            }
        }
        for entry in CopySupport.allowlist {
            let rules = CopySupport.copyRuleViolations(entry.text)
            if !rules.isEmpty { broken.append("\(entry.file) \(rules): \(entry.text)") }
        }
        #expect(broken.isEmpty, "문구 규칙 위반: \(broken)")
        // 대조군: 같은 검사가 어긴 글자를 잡는다.
        #expect(!CopySupport.copyRuleViolations("저장했습니다!").isEmpty)
    }

    @Test(
        "SEO-161 V27 (MY-05 V13) HighlightDetailView·BookDetailView·ActionDetailView 각각에 Menu(String(localized: .…More), systemImage: \"ellipsis\") 1번 / HighlightDetailView에 .disabled(!model.isMenuEnabled) 1번. 대조군: BookDetailView에 1번"
    )
    func detailMenusShareLabel() throws {
        let menuDisabled = ".disabled(!model.isMenuEnabled)"
        let highlight = try MovedCopy.read(Self.features + "HighlightDetail/HighlightDetailView.swift")
        let book = try MovedCopy.read(Self.features + "BookDetail/BookDetailView.swift")
        let action = try MovedCopy.read(Self.features + "ActionDetail/ActionDetailView.swift")

        for (source, symbol) in [(highlight, "highlightMore"), (book, "bookDetailMore"), (action, "actionDetailMore")] {
            #expect(
                MovedCopy.count(of: "Menu(String(localized: .\(symbol)), systemImage: \"ellipsis\")", in: source) == 1,
                "\(symbol)")
        }
        #expect(MovedCopy.count(of: menuDisabled, in: highlight) == 1)
        #expect(MovedCopy.count(of: menuDisabled, in: book) == 1)
    }

    @Test(
        "SEO-161 V28 (CAP-01 V25) CaptureView에 .captureCameraUnavailable 1번, .captureRetry 1번 이상(retryCamera()를 부름), .captureOpenSettings 1번"
    )
    func cameraUnavailableCopy() throws {
        let capture = try MovedCopy.code(Self.features + "Capture/CaptureView.swift")
        #expect(MovedCopy.count(of: "String(localized: .captureCameraUnavailable)", in: capture) == 1)
        #expect(MovedCopy.count(of: "String(localized: .captureRetry)", in: capture) >= 1)
        #expect(MovedCopy.count(of: "retryCamera()", in: capture) >= 1)
        #expect(MovedCopy.count(of: "String(localized: .captureOpenSettings)", in: capture) == 1)
    }

    @Test(
        "SEO-161 V29 (CAP-10 V11) CaptureView 위 막대 닫기 이름 .captureClose 1번 이상, \"완료\" 글자 버튼(Button(String(localized: .captureDone))·Button(\"완료\")) 0번, CaptureView·CaptureModel에 savedHere 0번. 대조군: 확인 카드의 Text(.captureDone) 1번"
    )
    func topCloseIsAlwaysX() throws {
        let capture = try MovedCopy.code(Self.features + "Capture/CaptureView.swift")
        let model = try MovedCopy.code(Self.features + "Capture/CaptureModel.swift")

        #expect(MovedCopy.count(of: "Button(String(localized: .captureDone))", in: capture) == 0)
        #expect(MovedCopy.count(of: "Button(\"완료\")", in: capture) == 0)
        #expect(MovedCopy.count(of: "savedHere", in: capture) == 0)
        #expect(MovedCopy.count(of: "savedHere", in: model) == 0)
        #expect(MovedCopy.count(of: ".accessibilityLabel(String(localized: .captureClose))", in: capture) >= 1)
        #expect(MovedCopy.count(of: "Text(.captureDone)", in: capture) == 1)
    }

    @Test(
        "SEO-161 V30 (IOS-30 V10) GuideSheet의 점 읽는 이름 .guidePagePosition( 1번, 그림 판 .accessibilityHidden(true) 1번 이상"
    )
    func dotsLabelAndHiddenIllustration() throws {
        let guide = try MovedCopy.code(Self.features + "Guide/GuideSheet.swift")
        #expect(MovedCopy.count(of: "String(localized: .guidePagePosition(", in: guide) == 1)
        #expect(MovedCopy.count(of: ".accessibilityHidden(true)", in: guide) >= 1)
    }

    @Test(
        "SEO-161 V31 (LIB-03 V17) BookAddView에 .libraryBookAddAddAndStart 1번, 값이 \"추가\"만인 버튼 0번, .autocorrectionDisabled() 2번(제목·저자 TextField 식에 하나씩), @FocusState 1번(제목 칸에 .focused), role: .close 1번. 대조군: 식 찾기가 두 사슬을 잡고 다음 줄은 넣지 않음"
    )
    func bookAddButtonSaysItStartsReading() throws {
        let symbols = try MovedCopy.symbolValues()
        let view = try MovedCopy.code(Self.features + "Library/BookAddView.swift")

        #expect(MovedCopy.count(of: "String(localized: .libraryBookAddAddAndStart)", in: view) == 1)
        let bareAdd =
            CopySupport.literals(in: view).filter { $0.text == "추가" }.count
            + MovedCopy.usedValues(in: view, symbols: symbols).filter { $0 == "추가" }.count
        #expect(bareAdd == 0)
        #expect(MovedCopy.count(of: ".autocorrectionDisabled()", in: view) == 2)
        #expect(MovedCopy.count(of: "@FocusState", in: view) == 1)
        #expect(MovedCopy.count(of: "role: .close", in: view) == 1)

        let fields = MovedCopy.calls(named: "TextField", in: view)
        let title = try #require(fields.first { $0.contains("$model.title") }, "제목 TextField 없음: \(fields)")
        let author = try #require(fields.first { $0.contains("$model.author") }, "저자 TextField 없음: \(fields)")
        #expect(MovedCopy.count(of: ".autocorrectionDisabled()", in: title) == 1, "제목 칸: \(title)")
        #expect(MovedCopy.count(of: ".autocorrectionDisabled()", in: author) == 1, "저자 칸: \(author)")
        #expect(MovedCopy.count(of: ".focused(", in: title) == 1, "제목 칸: \(title)")

        let sample = """
                    TextField(String(localized: .libraryAddTitlePlaceholder), text: $model.title)
                        .focused($focusedField, equals: .title)
                        .autocorrectionDisabled()
                    if let message = model.message {
                        Text(message)
                    }
                    TextField(String(localized: .libraryAddAuthorPlaceholder), text: $model.author)
                    .autocorrectionDisabled()
                    Text(.libraryAddDiscard)
            """
        let sampleFields = MovedCopy.calls(named: "TextField", in: sample)
        #expect(sampleFields.count == 2)
        #expect(sampleFields.allSatisfy { MovedCopy.count(of: ".autocorrectionDisabled()", in: $0) == 1 })
        #expect(sampleFields.allSatisfy { !$0.contains("Text(") })
    }

    @Test(
        "SEO-161 V32 (LIB-08 QA) FirstBookSection의 .libraryStartDuplicate 버튼 식에 .buttonStyle(.borderless) 1번. 대조군: 카드 행의 키보드 내리기 .onTapGesture 1번"
    )
    func duplicateStartButtonTakesItsOwnTap() throws {
        let view = try MovedCopy.code(Self.features + "Library/LibraryView.swift")
        let section = try MovedCopy.structBody(named: "FirstBookSection", in: view)

        let buttonStart = try #require(
            MovedCopy.standaloneRanges(of: "Button", in: section).first {
                section[$0.lowerBound...].hasPrefix("Button(String(localized: .libraryStartDuplicate))")
            },
            ".libraryStartDuplicate 버튼 없음"
        )
        let button = MovedCopy.viewExpression(from: buttonStart.lowerBound, in: section)
        #expect(MovedCopy.count(of: ".buttonStyle(.borderless)", in: button) == 1, "버튼 식: \(button)")

        let sectionStart = try #require(MovedCopy.standaloneRanges(of: "Section", in: section).first)
        let body = try #require(MovedCopy.block(after: "Section", in: String(section[sectionStart.lowerBound...])))
        let inside = body.dropFirst().drop { $0.isWhitespace }
        try #require(inside.hasPrefix("VStack"), "Section 첫 행이 VStack이 아님: \(inside.prefix(80))")
        let row = MovedCopy.viewExpression(from: inside.startIndex, in: body)
        #expect(MovedCopy.count(of: ".onTapGesture", in: row) == 1, "카드 행: \(row)")
    }

    @Test(
        "SEO-161 V33 (LIB-08 V9·MY-01 V14) \"아직 읽는 책이 없어요\"가 앱 소스와 카탈로그에 0번, LibraryView에 .libraryBookAddAddAndStart 0번·LibraryModel에 1번 / 내 문장·해보기 빈 상태(ContentUnavailableView 식)에 DSColor.surface·rect(cornerRadius 0번, …GoToLibrary가 dsSecondary로 1번씩, .mySentencesEmptyTitle·.actionListEmptyTitle 1번씩. 대조군: 식 찾기가 카드 배경과 다른 버튼 모양을 잡음"
    )
    func emptyStatesAndFirstBookTitle() throws {
        let symbols = try MovedCopy.symbolValues()
        var oldEmpty = 0
        var mySentencesTitle = 0
        var actionsTitle = 0
        for file in try MovedCopy.swiftFiles(in: "Chaekmeokja") {
            let code = try MovedCopy.code(file)
            oldEmpty += MovedCopy.shownCount(of: "아직 읽는 책이 없어요", in: code, symbols: symbols)
            mySentencesTitle += MovedCopy.count(of: "String(localized: .mySentencesEmptyTitle)", in: code)
            actionsTitle += MovedCopy.count(of: "String(localized: .actionListEmptyTitle)", in: code)
        }
        #expect(oldEmpty == 0)
        #expect(try MovedCopy.catalogKeys(containing: "아직 읽는 책이 없어요").isEmpty)
        #expect(mySentencesTitle == 1)
        #expect(actionsTitle == 1)

        let view = try MovedCopy.code(Self.features + "Library/LibraryView.swift")
        let model = try MovedCopy.code(Self.features + "Library/LibraryModel.swift")
        #expect(MovedCopy.count(of: ".libraryBookAddAddAndStart", in: view) == 0)
        #expect(MovedCopy.count(of: "String(localized: .libraryBookAddAddAndStart)", in: model) == 1)

        for (path, symbol) in [
            ("MySentences/MySentencesView.swift", "mySentencesGoToLibrary"),
            ("Actions/ActionListView.swift", "actionListGoToLibrary"),
        ] {
            let source = try MovedCopy.code(Self.features + path)
            let button = "String(localized: .\(symbol))"
            #expect(MovedCopy.count(of: button, in: source) == 1, "\(path)")
            let emptyState = try MovedCopy.emptyStateExpression(containing: button, in: source)
            #expect(MovedCopy.count(of: "DSColor.surface", in: emptyState) == 0, "\(path)")
            #expect(MovedCopy.count(of: "rect(cornerRadius", in: emptyState) == 0, "\(path)")
            #expect(MovedCopy.isSecondaryButton(button, in: emptyState), "\(path)")
        }

        let carded = """
            ContentUnavailableView {
                Label("빈", systemImage: "x")
            } actions: {
                Button(String(localized: .mySentencesGoToLibrary)) { go() }
                    .dsPrimary()
            }
            .background(DSColor.surface, in: .rect(cornerRadius: DSRadius.lg))
            Text(.mySentencesEmptyTitle)
            """
        let button = "String(localized: .mySentencesGoToLibrary)"
        let cardedExpression = try MovedCopy.emptyStateExpression(containing: button, in: carded)
        #expect(MovedCopy.count(of: "DSColor.surface", in: cardedExpression) == 1)
        #expect(MovedCopy.count(of: "Text(.mySentencesEmptyTitle)", in: cardedExpression) == 0)
        #expect(MovedCopy.isSecondaryButton(button, in: cardedExpression) == false)
    }

    @Test(
        "SEO-161 V34 (IOS-28 QA10-06 QA10-07) BookDetailView에 .navigationTitle(model?.title ?? \"\") 1번, HighlightDetailView에 .navigationTitle(String(localized: .highlightNavigationTitle)) 1번. 대조군: SettingsView에 .navigationTitle(String(localized: .settingsTitle)) 1번"
    )
    func detailScreensHaveBarTitle() throws {
        let book = try MovedCopy.read(Self.features + "BookDetail/BookDetailView.swift")
        #expect(MovedCopy.count(of: ".navigationTitle(model?.title ?? \"\")", in: book) == 1)
        let highlight = try MovedCopy.read(Self.features + "HighlightDetail/HighlightDetailView.swift")
        #expect(
            MovedCopy.count(of: ".navigationTitle(String(localized: .highlightNavigationTitle))", in: highlight) == 1)
        let settings = try MovedCopy.read(Self.features + "Settings/SettingsView.swift")
        #expect(MovedCopy.count(of: ".navigationTitle(String(localized: .settingsTitle))", in: settings) == 1)
    }

    @Test(
        "SEO-161 V35 (AUTH-04 QA12-01) AgreementView에 dynamicTypeSize.isAccessibilitySize 1번 이상, VStackLayout( 1번 이상, HStackLayout( 1번 이상. 대조군: 보기 접근성 이름 .agreementViewTerms·.agreementViewPrivacy 1번씩"
    )
    func agreementStacksRowsAtAccessibilitySizes() throws {
        let view = try MovedCopy.read(Self.features + "Agreement/AgreementView.swift")
        #expect(MovedCopy.count(of: "dynamicTypeSize.isAccessibilitySize", in: view) >= 1)
        #expect(MovedCopy.count(of: "VStackLayout(", in: view) >= 1)
        #expect(MovedCopy.count(of: "HStackLayout(", in: view) >= 1)
        for symbol in ["agreementViewTerms", "agreementViewPrivacy"] {
            #expect(MovedCopy.count(of: "String(localized: .\(symbol))", in: view) == 1, "\(symbol)")
        }
    }

    // MARK: - 도우미

    /// AUTH-04 V15·V17이 1번씩 세던 것(글자 대신 심볼).
    private static let agreementOnce = [
        "Text(.agreementHeader)",
        "Text(.agreementAgreeAll)",
        "Text(.agreementAgreeTerms)",
        "Text(.agreementAgreePrivacy)",
        ".accessibilityLabel(String(localized: .agreementViewTerms))",
        ".accessibilityLabel(String(localized: .agreementViewPrivacy))",
        "toggleAll()",
        "DSCheckMark(",
    ]

    /// `prefix`로 시작하는 버튼마다 그 식 끝까지(뒤 클로저 포함).
    private static func buttonExpressions(starting prefix: String, in source: String) -> [String] {
        MovedCopy.standaloneRanges(of: prefix, in: source).map {
            MovedCopy.viewExpression(from: $0.lowerBound, in: source)
        }
    }

    /// `needle` 앞의 가장 가까운 `ToolbarItem`부터 다음 `ToolbarItem` 앞까지.
    private static func toolbarItem(around needle: String, in source: String) -> String? {
        guard let found = source.range(of: needle) else { return nil }
        let start =
            source.range(of: "ToolbarItem", options: .backwards, range: source.startIndex..<found.lowerBound)?
            .lowerBound ?? found.lowerBound
        let end =
            source.range(of: "ToolbarItem", range: found.upperBound..<source.endIndex)?.lowerBound ?? source.endIndex
        return String(source[start..<end])
    }

    /// `.sheet(`마다 괄호 안 인자와 뒤 클로저 안 내용.
    private static func sheets(in source: String) -> [(arguments: String, content: String)] {
        var result: [(arguments: String, content: String)] = []
        var searchStart = source.startIndex
        while let found = source.range(of: ".sheet(", range: searchStart..<source.endIndex) {
            searchStart = found.upperBound
            let chars = Array(source[source.index(before: found.upperBound)...])
            let close = MovedCopy.closingIndex(chars, from: 0)
            let arguments = String(chars[1..<close])
            var next = close + 1
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count, chars[next] == "{" else {
                result.append((arguments, ""))
                continue
            }
            let end = MovedCopy.closingIndex(chars, from: next)
            result.append((arguments, String(chars[(next + 1)..<end])))
        }
        return result
    }
}
