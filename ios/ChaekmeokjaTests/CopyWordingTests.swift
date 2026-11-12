import Foundation
import Testing

@Suite
struct CopyWordingTests {
    @Test("REV-10 V11 직접 쓴 문장 시트는 문장 고치기, 버리기 확인은 고친 내용을 버릴까요")
    func reviewSheetWording() throws {
        let source = try Self.source(named: "ReviewView.swift")

        #expect(Self.count(of: "\"직접 쓴 문장 고치기\"", in: source) == 0)
        #expect(Self.count(of: "\"고친 글을 버릴까요?\"", in: source) == 0)
        #expect(Self.count(of: "\"문장 고치기\"", in: source) >= 1)
        #expect(Self.count(of: "\"고친 내용을 버릴까요?\"", in: source) == 1)
        // 대조군: 새로 쓰기 제목은 그대로 남는다.
        #expect(Self.count(of: "\"직접 입력\"", in: source) >= 1)
    }

    @Test("MY-05 V12 앱 문구에 변경 사항 버리기 0번, 고친 내용 버리기 4번 이상, 문자열에 수정·편집·변경 0번")
    func appWordingUsesFix() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja")
        try #require(!files.isEmpty, "앱 소스 파일을 찾지 못했다")

        var oldDiscardCount = 0
        var discardCount = 0
        var discardConfirmCount = 0
        var pageFixCount = 0
        var bannedOffenders: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            oldDiscardCount += Self.count(of: "\"변경 사항 버리기\"", in: source)
            discardCount += Self.count(of: "\"고친 내용 버리기\"", in: source)
            discardConfirmCount += Self.count(of: "\"고친 내용을 버릴까요?\"", in: source)
            pageFixCount += Self.count(of: "\"쪽수 고치기\"", in: source)
            for literal in Self.stringLiterals(in: source)
            where ["수정", "편집", "변경"].contains(where: { literal.contains($0) }) {
                bannedOffenders.append("\(file.lastPathComponent): \(literal)")
            }
        }

        #expect(oldDiscardCount == 0)
        // 고치기 시트가 늘면 같이 는다(2026-11-13-ios-edit-flow 해보기 고치기 시트). 4곳은 그대로 남아야 한다.
        #expect(discardCount >= 4)
        #expect(discardConfirmCount >= 4)
        #expect(bannedOffenders.isEmpty, "수정·편집·변경이 든 문자열: \(bannedOffenders)")
        // 대조군: 같은 셈이 그대로 둔 문구를 찾는다.
        #expect(pageFixCount >= 1)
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
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    /// 앱 소스에서 이름이 `name`인 파일 하나를 읽는다.
    private static func source(named name: String) throws -> String {
        let matches = try swiftFiles(in: "Chaekmeokja").filter { $0.lastPathComponent == name }
        try #require(matches.count == 1, "\(name)을 하나만 찾아야 한다: \(matches)")
        return try String(contentsOf: matches[0], encoding: .utf8)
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
