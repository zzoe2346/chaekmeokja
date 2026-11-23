import Foundation
import Testing

@Suite
struct SameWordsSourceTests {
    @Test("SET-05 V1 설정은 계정 지우기, 계정 지우기 화면 제목은 계정 지우기, 마지막 확인 버튼은 지우기")
    func accountDeleteWording() throws {
        let settings = try Self.appSource(named: "SettingsView.swift")
        #expect(Self.count(of: "Button(\"계정 지우기\"", in: settings) == 1)
        #expect(Self.count(of: "\"계정 삭제\"", in: settings) == 0)

        let deleteReason = try Self.appSource(named: "DeleteReasonView.swift")
        #expect(Self.count(of: "navigationTitle(\"계정 지우기\")", in: deleteReason) == 1)
        #expect(Self.count(of: "Button(\"지우기\", role: .destructive)", in: deleteReason) == 1)
        #expect(Self.count(of: "Button(\"삭제\"", in: deleteReason) == 0)
        // 대조군: 확인 알림 제목은 그대로 있다.
        #expect(Self.count(of: "\"계정을 지울까요?\"", in: deleteReason) == 1)
    }

    @Test("MY-09 V2 해보기 목록 밀어서 지우기 버튼은 지우기")
    func actionListSwipeWording() throws {
        let source = try Self.appSource(named: "ActionListView.swift")
        #expect(Self.count(of: "Label(\"지우기\", systemImage: \"trash\")", in: source) == 1)
        #expect(Self.count(of: "Label(\"삭제\"", in: source) == 0)
    }

    @Test("SET-05 V3 앱과 DesignSystem 소스의 주석 밖 문자열에 삭제 0번, 같은 셈이 지우기는 1번 이상")
    func noDeleteWordInStrings() throws {
        let literals = try Self.scopeLiterals()
        try #require(!literals.isEmpty, "소스 문자열을 찾지 못했다")

        let offenders = literals.filter { $0.literal.contains("삭제") }.map { "\($0.file): \($0.literal)" }
        #expect(offenders.isEmpty, "삭제가 든 문자열: \(offenders)")
        // 대조군: 같은 셈이 지우기는 찾는다.
        #expect(literals.filter { $0.literal.contains("지우기") }.count >= 1)
    }

    @Test("ACT-02 V9 해보기 제안의 건너뛰기 2번, 소스 문자열에 넘기기 0번, 되짚어 보기 건너뛰기 1번")
    func skipWording() throws {
        let suggest = try Self.appSource(named: "ActionSuggestView.swift")
        #expect(Self.count(of: "Button(\"건너뛰기\")", in: suggest) == 2)

        let literals = try Self.scopeLiterals()
        try #require(!literals.isEmpty, "소스 문자열을 찾지 못했다")
        let offenders = literals.filter { $0.literal == "넘기기" }.map(\.file)
        #expect(offenders.isEmpty, "넘기기 문자열이 있는 파일: \(offenders)")

        // 대조군: 되짚어 보기의 건너뛰기는 DS WarningCard(.unreadable)의 보조 버튼으로 그대로 있다.
        let review = try Self.appSource(named: "ReviewView.swift")
        #expect(Self.count(of: "kind: .unreadable", in: review) == 1)
    }

    @Test("SES-01 V11 책 고르기 버튼은 책 추가, 새 책 추가 0번, 책 추가 화면 제목은 책 추가")
    func bookPickerAddWording() throws {
        let picker = try Self.appSource(named: "BookPickerSheet.swift")
        #expect(Self.count(of: "Label(\"책 추가\", systemImage: \"plus\")", in: picker) == 1)
        #expect(Self.count(of: "\"새 책 추가\"", in: picker) == 0)

        // 대조군: 책 추가 화면 제목.
        let bookAdd = try Self.appSource(named: "BookAddView.swift")
        #expect(Self.count(of: "navigationTitle(\"책 추가\")", in: bookAdd) == 1)
    }

    @Test("LIB-04 V12 앱과 DesignSystem 소스의 주석 밖 문자열에 찾을 수 없어요 0번")
    func noCannotFindInStrings() throws {
        let literals = try Self.scopeLiterals()
        try #require(!literals.isEmpty, "소스 문자열을 찾지 못했다")
        let offenders = literals.filter { $0.literal.contains("찾을 수 없어요") }.map { "\($0.file): \($0.literal)" }
        #expect(offenders.isEmpty, "찾을 수 없어요가 든 문자열: \(offenders)")
        // 대조군: 같은 셈이 찾지 못했어요는 찾는다.
        #expect(literals.filter { $0.literal.contains("찾지 못했어요") }.count >= 1)
    }

    // MARK: - 소스 읽기

    private static var iosRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // ChaekmeokjaTests
            .deletingLastPathComponent()  // ios
    }

    /// `ios/` 아래 `folder`의 `.swift` 파일(아래 폴더 포함).
    private static func swiftFiles(in folder: String) throws -> [URL] {
        let directory = iosRoot.appendingPathComponent(folder, isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: directory, includingPropertiesForKeys: nil))
        // `Chaekmeokja/DebugOnly/`는 Release에 들어가지 않는 가짜 데이터라 화면 문구로 보지 않는다(SEO-134).
        return enumerator.compactMap { $0 as? URL }
            .filter { $0.pathExtension == "swift" && !$0.path.contains("/Chaekmeokja/DebugOnly/") }
    }

    /// 앱 소스에서 이름이 `name`인 파일 하나를 읽는다.
    private static func appSource(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
    }

    /// `ios/Chaekmeokja`와 `ios/Packages/DesignSystem/Sources`의 주석 밖 줄에 있는 문자열 리터럴.
    private static func scopeLiterals() throws -> [(file: String, literal: String)] {
        let files =
            try swiftFiles(in: "Chaekmeokja") + swiftFiles(in: "Packages/DesignSystem/Sources")
        var result: [(file: String, literal: String)] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            for literal in stringLiterals(in: withoutCommentLines(source)) {
                result.append((file: file.lastPathComponent, literal: literal))
            }
        }
        return result
    }

    /// 앞 공백 뒤 `//`로 시작하는 줄을 뺀다.
    private static func withoutCommentLines(_ source: String) -> String {
        source.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
            .joined(separator: "\n")
    }

    private static func count(of needle: String, in text: String) -> Int {
        text.components(separatedBy: needle).count - 1
    }

    /// 한 줄 안의 `"…"` 문자열 리터럴 내용. 문자열 밖의 `//` 뒤(주석)는 보지 않는다.
    private static func stringLiterals(in source: String) -> [String] {
        var literals: [String] = []
        for line in source.components(separatedBy: .newlines) {
            let chars = Array(line)
            var inString = false
            var current = ""
            var index = 0
            while index < chars.count {
                let char = chars[index]
                if inString {
                    if char == "\\", index + 1 < chars.count {
                        current.append(char)
                        current.append(chars[index + 1])
                        index += 2
                        continue
                    }
                    if char == "\"" {
                        literals.append(current)
                        current = ""
                        inString = false
                    } else {
                        current.append(char)
                    }
                } else {
                    if char == "/", index + 1 < chars.count, chars[index + 1] == "/" {
                        break
                    }
                    if char == "\"" {
                        inString = true
                    }
                }
                index += 1
            }
        }
        return literals
    }
}
