import Foundation
import Testing

/// 화면이 캡슐·펼침 줄·이동 줄·책 색 머리를 쓰는지 소스로 본다(SEO-228).
/// 값과 동작은 화면 모델 테스트(`LibraryDisclosureRowTests`, `BookDetailDisclosureTests` 등)가 보고,
/// 여기서는 화면이 그 부품에 이어졌는지만 본다. 셈마다 대조군을 붙인다.
@Suite
struct CapsuleScreensSourceTests {
    private static let features = "Chaekmeokja/Features/"
    private static let bookDetail = features + "BookDetail/BookDetailView.swift"
    private static let library = features + "Library/LibraryView.swift"
    private static let actionList = features + "Actions/ActionListView.swift"
    private static let actionDetail = features + "ActionDetail/ActionDetailView.swift"
    private static let settings = features + "Settings/SettingsView.swift"
    private static let mySentences = features + "MySentences/MySentencesView.swift"

    /// `.dsCapsule()` 또는 `.dsCapsule(.tint)`.
    private static let tintCapsule = #"\.dsCapsule\((\.tint)?\)"#

    // MARK: - V2 본문 동작은 캡슐

    @Test(
        "SEO-228 V2 책 상세·서재·해보기 탭·해보기 상세·설정·내 문장 소스 → Button·NavigationLink 사슬에 .foregroundStyle(DSColor.brand) 0번. 대조군: 셈이 글자 버튼은 찾고 카드 안 brand 글자는 넘김"
    )
    func noBrandTextButtons() throws {
        for path in [
            Self.bookDetail, Self.library, Self.actionList, Self.actionDetail, Self.settings, Self.mySentences,
        ] {
            let code = try MovedCopy.code(path)
            let offenders = Self.expressions(of: ["Button", "NavigationLink"], in: code).filter {
                Self.topLevelCount(of: ".foregroundStyle(DSColor.brand)", in: $0) > 0
            }
            #expect(offenders.isEmpty, "\(path): \(offenders)")
        }

        // 대조군: 글자 버튼 사슬은 찾고, 라벨 안 글자색은 세지 않는다.
        let textButton = "Button(more) { model.showAllSessions() }\n    .foregroundStyle(DSColor.brand)"
        #expect(Self.expressions(of: ["Button"], in: textButton).count == 1)
        #expect(Self.topLevelCount(of: ".foregroundStyle(DSColor.brand)", in: textButton) == 1)
        let card = "Button { open() } label: { Text(t).foregroundStyle(DSColor.brand) }\n    .buttonStyle(.plain)"
        #expect(Self.expressions(of: ["Button"], in: card).count == 1)
        #expect(Self.topLevelCount(of: ".foregroundStyle(DSColor.brand)", in: card) == 0)
    }

    @Test(
        "SEO-228 V2 문장 다시 시도(책 상세 retryHighlights, 내 문장 retryMore)와 설정 \"설정 열기\" 버튼 → .dsCapsule(), 설정 열기에 .dsText() 0번. 대조군: 캡슐 정규식은 .dsCapsule(.filled)를 넘김"
    )
    func retryAndSettingsUseCapsule() throws {
        let checks: [(path: String, needle: String)] = [
            (Self.bookDetail, "retryHighlights"),
            (Self.mySentences, "retryMore"),
            (Self.settings, ".settingsOpenSystemSettings"),
        ]
        for check in checks {
            let code = try MovedCopy.code(check.path)
            let buttons = Self.expressions(of: ["Button"], in: code).filter { $0.contains(check.needle) }
            #expect(buttons.count == 1, "\(check.path) \(check.needle) 버튼: \(buttons)")
            for button in buttons {
                #expect(DSSource.regexCount(of: Self.tintCapsule, in: button) == 1, "\(check.path): \(button)")
                #expect(MovedCopy.count(of: ".dsText()", in: button) == 0, "\(check.path): \(button)")
            }
        }

        // 대조군
        #expect(DSSource.regexCount(of: Self.tintCapsule, in: "Button(x) {}.dsCapsule()") == 1)
        #expect(DSSource.regexCount(of: Self.tintCapsule, in: "Button(x) {}.dsCapsule(.tint)") == 1)
        #expect(DSSource.regexCount(of: Self.tintCapsule, in: "Button(x) {}.dsCapsule(.filled)") == 0)
    }

    @Test(
        "SEO-228 V2 서재 FirstBookSection의 \"그 책으로 독서 시작\" 버튼 → .dsCapsule(.filled), 그 칸에 꽉 찬 캡슐 1번. 아래 막대 주 버튼이 있는 책 상세 → .dsCapsule(.filled) 0번"
    )
    func filledCapsuleOnlyOnce() throws {
        let library = try MovedCopy.code(Self.library)
        let section = try MovedCopy.structBody(named: "FirstBookSection", in: library)
        let duplicate = Self.expressions(of: ["Button"], in: section).filter {
            $0.contains(".libraryStartDuplicate")
        }
        #expect(duplicate.count == 1, "\(duplicate)")
        #expect(duplicate.allSatisfy { MovedCopy.count(of: ".dsCapsule(.filled)", in: $0) == 1 }, "\(duplicate)")
        #expect(MovedCopy.count(of: ".dsCapsule(.filled)", in: section) == 1)

        let bookDetail = try MovedCopy.code(Self.bookDetail)
        #expect(MovedCopy.count(of: ".dsCapsule(.filled)", in: bookDetail) == 0)
        // 대조군: 책 상세에는 아래 막대 주 버튼이 있다.
        #expect(MovedCopy.count(of: ".dsGlass(prominent: true)", in: bookDetail) >= 1)
    }

    // MARK: - V3 모두 보기는 이동 줄

    @Test(
        "SEO-228 V3 BookDetailView → DSNavRow 2번 이상, NavigationLink 사슬마다 DSNavRow가 든다. 대조군: 글자 라벨 NavigationLink(all) 사슬은 DSNavRow가 없다고 셈"
    )
    func showAllRowsAreNavRows() throws {
        let code = try MovedCopy.code(Self.bookDetail)
        #expect(DSSource.wordCount(of: "DSNavRow", in: DSSource.codeWithoutStrings(code)) >= 2)
        let links = Self.expressions(of: ["NavigationLink"], in: code)
        let plain = links.filter { DSSource.wordCount(of: "DSNavRow", in: $0) == 0 }
        #expect(plain.isEmpty, "\(plain)")

        // 대조군
        let old = "NavigationLink(all) {\n    MySentencesView(bookId: id)\n}\n.foregroundStyle(DSColor.brand)"
        let oldLinks = Self.expressions(of: ["NavigationLink"], in: old)
        #expect(oldLinks.count == 1)
        #expect(oldLinks.allSatisfy { DSSource.wordCount(of: "DSNavRow", in: $0) == 0 })
        let new = "NavigationLink {\n    MySentencesView(bookId: id)\n} label: {\n    DSNavRow { Text(all) }\n}"
        #expect(Self.expressions(of: ["NavigationLink"], in: new).allSatisfy { $0.contains("DSNavRow") })
    }

    // MARK: - V4 펼치기는 목록 끝 펼침 줄

    @Test(
        "SEO-228 V4 서재·책 상세·해보기 탭 → 펼침·접기 Button 0번, DSDisclosureRow(서재 3번 이상, 다 읽은 책 줄에 finishedTitleText, 해본 것 줄에 isDoneExpanded). 서재 섹션 header에 펼침 Button 0번(책 추가 +는 됨, SEO-256)"
    )
    func expandersAreDisclosureRows() throws {
        let library = try MovedCopy.code(Self.library)
        let bookDetail = try MovedCopy.code(Self.bookDetail)
        let actionList = try MovedCopy.code(Self.actionList)
        let cases: [(name: String, code: String, calls: [String], minimum: Int)] = [
            (
                "LibraryView", library,
                [
                    "expandPending()", "collapsePending()", "expandFinishedBooks()", "collapseFinishedBooks()",
                    "showAllReadingBooks()", "hideAllReadingBooks()",
                ], 3
            ),
            ("BookDetailView", bookDetail, ["showAllSessions()", "hideAllSessions()"], 1),
            ("ActionListView", actionList, ["expandDone()", "collapseDone()"], 1),
        ]
        for item in cases {
            let buttons = Self.expressions(of: ["Button"], in: item.code).filter { button in
                item.calls.contains { button.contains($0) }
            }
            #expect(buttons.isEmpty, "\(item.name) 펼침 Button: \(buttons)")
            #expect(DSSource.callCount(of: "DSDisclosureRow", in: item.code) >= item.minimum, "\(item.name)")
        }

        let libraryRows = Self.expressions(of: ["DSDisclosureRow"], in: library)
        #expect(libraryRows.contains { $0.contains("finishedTitleText") }, "\(libraryRows)")
        let doneRows = Self.expressions(of: ["DSDisclosureRow"], in: actionList)
        #expect(doneRows.contains { $0.contains("isDoneExpanded") }, "\(doneRows)")

        // 머리의 책 추가 +(SEO-256)는 펼침이 아니라 된다. 펼침·접기를 부르는 Button만 센다.
        let libraryCalls = cases[0].calls
        let headerButtons = Self.headerBlocks(in: library).filter { block in
            Self.expressions(of: ["Button"], in: block).contains { button in
                libraryCalls.contains { button.contains($0) }
            }
        }
        #expect(headerButtons.isEmpty, "\(headerButtons)")

        // 대조군: 셈이 지금 모양의 머리 버튼과 펼침 Button을 찾는다.
        let old = """
            Section { rows } header: {
                HStack { Text(.libraryReadingHeader); Button(more) { Task { await model.showAllReadingBooks() } } }
            }
            """
        #expect(Self.headerBlocks(in: old).count == 1)
        #expect(Self.headerBlocks(in: old).allSatisfy { !Self.expressions(of: ["Button"], in: $0).isEmpty })
        #expect(Self.expressions(of: ["Button"], in: old).contains { $0.contains("showAllReadingBooks()") })
    }

    // MARK: - V5 책 상세 머리

    @Test(
        "SEO-228 V5 BookDetailView → BookTintHeader( 1번이고 그 식에 model.headerPaletteIndex와 StatusChip(model.statusChipText). 대조군: 셈이 MyBookTintHeader(는 세지 않음"
    )
    func bookDetailUsesTintHeader() throws {
        let code = try MovedCopy.code(Self.bookDetail)
        #expect(DSSource.callCount(of: "BookTintHeader", in: code) == 1)
        let headers = Self.expressions(of: ["BookTintHeader"], in: code)
        #expect(headers.count == 1)
        for header in headers {
            #expect(header.contains("model.headerPaletteIndex"), "\(header)")
            #expect(header.contains("StatusChip(model.statusChipText)"), "\(header)")
        }

        // 대조군
        #expect(DSSource.callCount(of: "BookTintHeader", in: "MyBookTintHeader(title: t)") == 0)
    }

    // MARK: - V8 해봤어요 햅틱

    @Test(
        "SEO-228 V8 ActionDetailView → .sensoryFeedback(.success 1번 이상이고 모두 successFeedbackCount를 본다. 대조군: 셈이 다른 trigger는 가려냄"
    )
    func markDoneHaptic() throws {
        let code = try MovedCopy.code(Self.actionDetail)
        let feedbacks = Self.modifierArguments(named: ".sensoryFeedback(.success", in: code)
        #expect(!feedbacks.isEmpty)
        #expect(feedbacks.allSatisfy { $0.contains("successFeedbackCount") }, "\(feedbacks)")

        // 대조군
        let other = Self.modifierArguments(
            named: ".sensoryFeedback(.success", in: "x.sensoryFeedback(.success, trigger: model.isDone)")
        #expect(other.count == 1)
        #expect(!other.allSatisfy { $0.contains("successFeedbackCount") })
    }

    // MARK: - 도우미

    /// `names`로 시작하는 식마다(`Name(`과 `Name {` 둘 다) 그 식 끝까지(뒤 클로저와 `.수식어(…)` 사슬).
    private static func expressions(of names: [String], in code: String) -> [String] {
        names.flatMap { name in
            (MovedCopy.standaloneRanges(of: "\(name)(", in: code)
                + MovedCopy.standaloneRanges(of: "\(name) {", in: code))
                .map { MovedCopy.viewExpression(from: $0.lowerBound, in: code) }
        }
    }

    /// 식의 맨 바깥(괄호·중괄호 안이 아닌 곳)에 `needle`이 나온 수. 문자열 안은 세지 않는다.
    private static func topLevelCount(of needle: String, in expression: String) -> Int {
        let chars = Array(expression)
        let target = Array(needle)
        var depth = 0
        var inString = false
        var count = 0
        var index = 0
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else if depth == 0, index + target.count <= chars.count,
                Array(chars[index..<index + target.count]) == target
            {
                count += 1
                index += target.count
                continue
            } else {
                switch char {
                case "\"": inString = true
                case "(", "{", "[": depth += 1
                case ")", "}", "]": depth -= 1
                default: break
                }
            }
            index += 1
        }
        return count
    }

    /// `header:` 뒤 첫 `{`부터 그 짝 `}`까지, 나온 곳마다.
    private static func headerBlocks(in code: String) -> [String] {
        MovedCopy.standaloneRanges(of: "header:", in: code).compactMap { range in
            let chars = Array(code[range.upperBound...])
            guard let open = chars.firstIndex(of: "{") else { return nil }
            return String(chars[open...MovedCopy.closingIndex(chars, from: open)])
        }
    }

    /// `name`(여는 괄호 포함)이 나온 곳마다 그 괄호 안의 인자 글자.
    private static func modifierArguments(named name: String, in code: String) -> [String] {
        var results: [String] = []
        var searchStart = code.startIndex
        while let range = code.range(of: name, range: searchStart..<code.endIndex) {
            searchStart = range.upperBound
            let chars = Array(code[range.lowerBound...])
            guard let open = chars.firstIndex(of: "(") else { continue }
            results.append(String(chars[open...MovedCopy.closingIndex(chars, from: open)]))
        }
        return results
    }
}
