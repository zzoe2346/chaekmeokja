import APIClient
import Foundation
import Testing

@testable import Chaekmeokja

/// 버튼과 제목이 하는 일을 말한다(`2026-11-16-ios-qa13-polish` 11, 12, 13, 15).
/// 값은 화면 모델로, 화면 모양은 소스(주석 줄 뺌)로 본다.
@Suite
@MainActor
struct HonestLabelsTests {
    // MARK: - V16 책 상세 해보기 줄

    @Test(
        """
        LIB-04 V16 S15 해보기 줄 소스: DSCheckMark( 1번 이상(isDone으로 켬), "해본 것"·statusText 글자 줄 0번, \
        출처 줄 0번 / 해본 것 줄 → 체크 켜짐, 해볼 것 → 꺼짐 / 원을 눌러도 상태 PATCH 0번, 줄 누르기 → S18 경로 1개
        """
    )
    func bookDetailActionRowsUseReadOnlyCheck() async throws {
        let actionsAPI = FakeActionsAPI(
            todo: [
                .success(
                    BookDetailFixtures.actionPage(
                        [ActionListFixtures.todo("act_1", content: "오늘 2분만 읽기")], todo: 1, done: 1))
            ],
            done: [
                .success(
                    BookDetailFixtures.actionPage(
                        [ActionListFixtures.done("done_1", content: "산책하며 생각하기")], todo: 1, done: 1))
            ]
        )
        let harness = BookDetailHarness(
            id: "bk_1",
            bookDetailAPI: FakeBookDetailAPI(.success(BookDetailFixtures.book(id: "bk_1", actionCount: 2))),
            actionsAPI: actionsAPI
        )
        await harness.model.onAppear()

        // 해볼 것 → 꺼짐, 해본 것 → 켜짐
        let rows = harness.model.actionRows
        #expect(rows.map(\.id) == ["act_1", "done_1"])
        #expect(rows.map(\.isDone) == [false, true])

        // 줄 누르기 → S18 하나, 상태 PATCH 없음
        harness.model.selectAction(id: "done_1")
        #expect(harness.recorder.routes == [AppRoute.action("done_1")])
        #expect(actionsAPI.updateCalls.isEmpty)

        // 소스: 원은 보기 전용(화면과 모델에 해보기 상태 바꾸기가 없음)
        let view = try Self.sourceWithoutComments(at: Self.bookDetailView)
        let model = try Self.sourceWithoutComments(at: Self.bookDetailModel)
        #expect(Self.count(of: "actionsAPI.update(", in: view) == 0)
        #expect(Self.count(of: "actionsAPI.update(", in: model) == 0)

        // 소스: 체크 원 + 문구
        #expect(Self.count(of: "DSCheckMark(", in: view) >= 1)
        let checkMarks = Self.calls(named: "DSCheckMark", in: view)
        #expect(checkMarks.contains { $0.contains("isDone") }, "DSCheckMark 호출: \(checkMarks)")

        // 소스: "해본 것"/"해볼 것" 글자 줄 없음(VoiceOver 문구로만 쓸 수 있다)
        let statusLines = Self.lines(containing: ["statusText", "\"해본 것", "\"해볼 것"], in: view)
            .filter { !$0.contains(".accessibility") }
        #expect(statusLines.isEmpty, "그리는 상태 글자 줄: \(statusLines)")

        // 소스: 출처 줄 없음(출처 줄은 S14에만)
        #expect(Self.count(of: "sourceText", in: view) == 0)
        #expect(Self.count(of: ".sources", in: view) == 0)
        // `bookTitleMaxLength`(고치기 시트 상한)는 출처가 아니다.
        #expect(Self.count(of: "bookTitle", in: view) - Self.count(of: "bookTitleMaxLength", in: view) == 0)

        // 대조군: 같은 줄 찾기가 지금 모양(문구 아래 상태 글자 줄)을 잡는다.
        let twoLine = """
                        } label: {
                            twoLineRow(row.content, row.statusText)
                        }
            """
        let sampleLines = Self.lines(containing: ["statusText"], in: twoLine)
        #expect(sampleLines.filter { !$0.contains(".accessibility") }.count == 1)
    }

    // MARK: - V17 책 추가 시트

    @Test(
        """
        LIB-03 V17 BookAddView.swift에 "추가하고 독서 시작" 1번, Button("추가") 0번, .autocorrectionDisabled() 2번\
        (제목·저자 TextField 식에 하나씩), @FocusState 1번(제목 칸에 .focused), role: .close 1번
        """
    )
    func bookAddButtonSaysItStartsReading() throws {
        let view = try Self.sourceWithoutComments(at: Self.bookAddView)

        #expect(Self.count(of: "\"추가하고 독서 시작\"", in: view) == 1)
        #expect(Self.count(of: "Button(\"추가\")", in: view) == 0)
        #expect(Self.count(of: ".autocorrectionDisabled()", in: view) == 2)
        #expect(Self.count(of: "@FocusState", in: view) == 1)
        #expect(Self.count(of: "role: .close", in: view) == 1)

        // 제목, 저자 칸 각각의 TextField 식(수식어 사슬까지)
        let fields = Self.calls(named: "TextField", in: view)
        let title = try #require(fields.first { $0.contains("$model.title") }, "제목 TextField 없음: \(fields)")
        let author = try #require(fields.first { $0.contains("$model.author") }, "저자 TextField 없음: \(fields)")
        #expect(Self.count(of: ".autocorrectionDisabled()", in: title) == 1, "제목 칸: \(title)")
        #expect(Self.count(of: ".autocorrectionDisabled()", in: author) == 1, "저자 칸: \(author)")
        #expect(Self.count(of: ".focused(", in: title) == 1, "제목 칸: \(title)")

        // 대조군: 식 찾기가 한 단계 들여 쓴 사슬과 같은 들여쓰기 사슬을 모두 잡고, 다음 줄은 넣지 않는다.
        let sample = """
                    TextField("책 제목", text: $model.title)
                        .focused($focusedField, equals: .title)
                        .autocorrectionDisabled()
                    if let message = model.message {
                        Text(message)
                    }
                    TextField("저자", text: $model.author)
                    .autocorrectionDisabled()
                    Text("다음")
            """
        let sampleFields = Self.calls(named: "TextField", in: sample)
        #expect(sampleFields.count == 2)
        #expect(sampleFields.allSatisfy { Self.count(of: ".autocorrectionDisabled()", in: $0) == 1 })
        #expect(sampleFields.allSatisfy { !$0.contains("Text(") })
    }

    // MARK: - V19 해보기 제안 제목

    @Test(
        """
        ACT-02 V19 ActionSuggestModel.title == "이번 독서 문장으로 해볼 만한 것", Chaekmeokja/에 "오늘 먹은 문장으로" 0번 \
        / 503 ACTION_UNAVAILABLE(제안 0개) → screenTitle "제안을 만들지 못했어요" / 제안 3개 → "이번 독서 문장으로 해볼 만한 것". \
        대조군: 실패 상태에서도 X(role: .close)와 "건너뛰기"가 모두 있음
        """
    )
    func suggestTitleTellsWhatHappened() async throws {
        #expect(ActionSuggestModel.title == "이번 독서 문장으로 해볼 만한 것")
        let app = try Self.appSourcesWithoutComments()
        #expect(Self.count(of: "오늘 먹은 문장으로", in: app) == 0)

        // 제안을 만들지 못함(503) → 실패 제목
        let failed = await ActionSuggestHarness.loaded(.failure(ActionSuggestFixtures.unavailable))
        try #require(failed.model.phase == .unavailable)
        #expect(failed.model.cards.isEmpty)
        #expect(failed.model.screenTitle == "제안을 만들지 못했어요")

        // 제안 3개 → 늘 같은 제목
        let proposed = await ActionSuggestHarness.loaded(.success(ActionSuggestFixtures.proposed(slots: [1, 2, 3])))
        try #require(proposed.model.phase == .proposed)
        #expect(proposed.model.cards.count == 3)
        #expect(proposed.model.screenTitle == "이번 독서 문장으로 해볼 만한 것")

        // 화면이 그 값을 제목으로 그린다.
        let view = try Self.sourceWithoutComments(at: Self.actionSuggestView)
        #expect(Self.count(of: "screenTitle", in: view) >= 1)

        // 대조군: X는 어느 상태에서나(상태 분기 밖), "건너뛰기"는 실패(.unavailable) 분기에도 있다.
        #expect(Self.count(of: "role: .close", in: view) == 1)
        let closeHeads = Self.enclosingHeads(ofFirstLineContaining: "role: .close", in: view)
        try #require(!closeHeads.isEmpty, "role: .close 줄 없음")
        let closeBranches = closeHeads.filter(Self.isBranchHead)
        #expect(closeBranches.isEmpty, "X를 감싼 분기: \(closeBranches)")

        let skipHeads = Self.enclosingHeadsOfEveryLine(containing: "\"건너뛰기\"", in: view)
        #expect(skipHeads.count >= 1)
        #expect(
            skipHeads.contains { heads in heads.contains { Self.isBranchHead($0) && $0.contains(".unavailable") } },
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
        let gatedHeads = Self.enclosingHeads(ofFirstLineContaining: "role: .close", in: gated)
        #expect(gatedHeads.contains(where: Self.isBranchHead))
    }

    // MARK: - V20 되짚어 보기 버튼

    @Test(
        """
        REV-12 V20 사진 3장: 1·2번째 → "다음 사진", 3번째 → "마치기", 앞 사진에서 3개를 남겨도 같음 \
        (3번째에서 하나를 빼도 "마치기") / 사진 0장 → "마치기". 대조군: ReviewModel.swift에 "남기고" 0번
        """
    )
    func reviewButtonDropsCount() async throws {
        let marked = [ReviewFixtures.marked(1, 1), ReviewFixtures.marked(3, 4), ReviewFixtures.marked(6, 6)]
        let photos = [
            ReviewFixtures.photo("ph_1", shotOrder: 1, status: .ready, marked: marked),
            ReviewFixtures.photo("ph_2", shotOrder: 2, status: .ready, marked: marked),
            ReviewFixtures.photo("ph_3", shotOrder: 3, status: .ready, marked: marked),
        ]
        let harness = ReviewSelectHarness(reviewAPI: FakeReviewAPI(ReviewFixtures.fresh(photos, pollAfterMs: nil)))
        let model = harness.model
        await model.onAppear()

        // 1번째: 3개를 남김
        try #require(model.current?.photoId == "ph_1")
        try #require(model.selection(photoId: "ph_1")?.keepCount == 3)
        #expect(model.nextButtonText == "다음 사진")

        // 2번째
        model.showNext()
        try #require(model.current?.photoId == "ph_2")
        try #require(model.selection(photoId: "ph_2")?.keepCount == 3)
        #expect(model.nextButtonText == "다음 사진")

        // 3번째(마지막)
        model.showNext()
        try #require(model.current?.photoId == "ph_3")
        try #require(model.selection(photoId: "ph_3")?.keepCount == 3)
        #expect(model.nextButtonText == "마치기")

        // 남길 개수가 바뀌어도 같은 문구
        model.toggle(ReviewRange(start: 6, end: 6))
        try #require(model.selection(photoId: "ph_3")?.keepCount == 2)
        #expect(model.nextButtonText == "마치기")

        // 사진 0장
        let empty = ReviewSelectHarness(reviewAPI: FakeReviewAPI(ReviewFixtures.fresh([], pollAfterMs: nil)))
        await empty.model.onAppear()
        try #require(empty.model.photos.isEmpty)
        #expect(empty.model.nextButtonText == "마치기")

        // 대조군: 숫자를 붙이는 문구가 없다.
        let source = try Self.sourceWithoutComments(at: Self.reviewModel)
        #expect(Self.count(of: "남기고", in: source) == 0)
    }

    // MARK: - 소스 읽기

    private static let bookDetailView = "Chaekmeokja/Features/BookDetail/BookDetailView.swift"
    private static let bookDetailModel = "Chaekmeokja/Features/BookDetail/BookDetailModel.swift"
    private static let bookAddView = "Chaekmeokja/Features/Library/BookAddView.swift"
    private static let actionSuggestView = "Chaekmeokja/Features/ActionSuggest/ActionSuggestView.swift"
    private static let reviewModel = "Chaekmeokja/Features/Review/ReviewModel.swift"

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    private static func sourceWithoutComments(at path: String) throws -> String {
        try withoutCommentLines(String(contentsOf: iosRoot.appendingPathComponent(path), encoding: .utf8))
    }

    private static func withoutCommentLines(_ text: String) -> String {
        text.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    /// `Chaekmeokja/` 아래 모든 `.swift`를 주석 줄을 빼고 이어 붙인 것.
    private static func appSourcesWithoutComments() throws -> String {
        let directory = iosRoot.appendingPathComponent("Chaekmeokja", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        let files = enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
        try #require(!files.isEmpty)
        return try files.map { try withoutCommentLines(String(contentsOf: $0, encoding: .utf8)) }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 낱말 하나라도 담은 줄(앞뒤 공백 뺌).
    private static func lines(containing needles: [String], in text: String) -> [String] {
        text.components(separatedBy: "\n")
            .filter { line in needles.contains { line.contains($0) } }
            .map { $0.trimmingCharacters(in: .whitespaces) }
    }

    // MARK: 식 찾기

    /// `name(`으로 시작하는 호출 식마다 그 식 끝까지(괄호, 뒤 클로저, `라벨:` 클로저, `.수식어(…)` 사슬).
    /// 사슬은 들여쓰기와 줄바꿈에 기대지 않고 글자로 이어 읽는다.
    private static func calls(named name: String, in source: String) -> [String] {
        var result: [String] = []
        var searchStart = source.startIndex
        while let found = source.range(of: "\(name)(", range: searchStart..<source.endIndex) {
            let before = found.lowerBound == source.startIndex ? nil : source[source.index(before: found.lowerBound)]
            if let before, before.isLetter || before.isNumber || before == "_" {
                searchStart = found.upperBound
                continue
            }
            result.append(viewExpression(from: found.lowerBound, in: source))
            searchStart = found.upperBound
        }
        return result
    }

    private static func viewExpression(from start: String.Index, in source: String) -> String {
        let chars = Array(source[start...])
        var index = identifierEnd(chars, from: 0)
        while true {
            var next = index
            while next < chars.count, chars[next].isWhitespace { next += 1 }
            guard next < chars.count else { break }
            let char = chars[next]
            if char == "(" || char == "{" {
                // 줄을 바꾼 뒤의 `(`, `{`는 다음 문장이라 넣지 않는다.
                if char == "(", chars[index..<next].contains(where: \.isNewline) { break }
                index = closingIndex(chars, from: next) + 1
            } else if char == "." {
                let end = identifierEnd(chars, from: next + 1)
                guard end > next + 1 else { break }
                index = end
            } else if char.isLetter {
                // `label:`, `actions:` 같은 뒤 클로저 라벨
                var end = identifierEnd(chars, from: next)
                guard end < chars.count, chars[end] == ":" else { break }
                end += 1
                var brace = end
                while brace < chars.count, chars[brace].isWhitespace { brace += 1 }
                guard brace < chars.count, chars[brace] == "{" else { break }
                index = end
            } else {
                break
            }
        }
        return String(chars[0..<min(index, chars.count)])
    }

    private static func identifierEnd(_ chars: [Character], from start: Int) -> Int {
        var index = start
        while index < chars.count, chars[index].isLetter || chars[index].isNumber || chars[index] == "_" {
            index += 1
        }
        return index
    }

    /// `start`의 여는 괄호와 짝인 닫는 괄호 자리. 문자열 안의 괄호는 세지 않는다. 짝이 없으면 끝.
    private static func closingIndex(_ chars: [Character], from start: Int) -> Int {
        var depth = 0
        var inString = false
        var index = start
        while index < chars.count {
            let char = chars[index]
            if inString {
                if char == "\\" {
                    index += 2
                    continue
                }
                if char == "\"" { inString = false }
            } else {
                switch char {
                case "\"": inString = true
                case "(", "{", "[": depth += 1
                case ")", "}", "]":
                    depth -= 1
                    if depth == 0 { return index }
                default: break
                }
            }
            index += 1
        }
        return chars.count - 1
    }

    // MARK: 감싼 줄 찾기

    /// 그 줄을 감싼 줄들(안쪽부터, 앞뒤 공백 뺌). 위로 올라가며 들여쓰기가 더 얕은 첫 줄을 차례로 모은다.
    private static func enclosingHeads(ofLineAt lineIndex: Int, in lines: [String]) -> [String] {
        var heads: [String] = []
        var indent = indentation(of: lines[lineIndex])
        var index = lineIndex - 1
        while index >= 0, indent > 0 {
            let line = lines[index]
            index -= 1
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }
            let lineIndent = indentation(of: line)
            if lineIndent < indent {
                heads.append(trimmed)
                indent = lineIndent
            }
        }
        return heads
    }

    private static func enclosingHeads(ofFirstLineContaining needle: String, in source: String) -> [String] {
        let lines = source.components(separatedBy: "\n")
        guard let found = lines.firstIndex(where: { $0.contains(needle) }) else { return [] }
        return enclosingHeads(ofLineAt: found, in: lines)
    }

    private static func enclosingHeadsOfEveryLine(containing needle: String, in source: String) -> [[String]] {
        let lines = source.components(separatedBy: "\n")
        return lines.indices.filter { lines[$0].contains(needle) }.map { enclosingHeads(ofLineAt: $0, in: lines) }
    }

    /// 상태로 가르는 줄(`if`, `else`, `case`, `switch`, `guard`).
    private static func isBranchHead(_ head: String) -> Bool {
        ["if ", "} else", "else ", "case ", "switch ", "guard "].contains { head.hasPrefix($0) }
    }

    private static func indentation(of line: String) -> Int {
        line.prefix { $0 == " " }.count
    }
}
