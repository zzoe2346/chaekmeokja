import DesignSystem
import Foundation
import Testing

@MainActor
@Suite
struct ComponentGalleryTests {
    private static let middleDot: Unicode.Scalar = "\u{00B7}"

    @Test("IOS-10 V20 컴포넌트 보기는 7종 모두 칸을 갖고, SelectRow는 선택됨·선택 안 됨·2문장 묶음, ActionCard는 고름·안 고름·목록용 칸이 있다")
    func sections() throws {
        let sections = ComponentGallery.sections
        let components = [
            "Button", "SentenceCard", "SelectRow", "PhotoCell", "ProgressBanner", "ActionCard", "WarningCard",
        ]
        for name in components {
            let section = sections.first { $0.component == name }
            #expect(section != nil, "\(name) 칸 묶음이 없다: \(sections.map(\.component))")
            #expect(section?.cells.isEmpty == false, "\(name) 칸이 비었다")
        }

        let selectRow = try #require(sections.first { $0.component == "SelectRow" })
        let selectRowTitles = selectRow.cells.map(\.title)
        #expect(selectRowTitles.contains("선택됨"), "SelectRow 칸: \(selectRowTitles)")
        #expect(selectRowTitles.contains("선택 안 됨"), "SelectRow 칸: \(selectRowTitles)")
        #expect(selectRowTitles.contains("2문장 묶음"), "SelectRow 칸: \(selectRowTitles)")

        let actionCard = try #require(sections.first { $0.component == "ActionCard" })
        let actionCardTitles = actionCard.cells.map(\.title)
        #expect(actionCardTitles.contains("고름"), "ActionCard 칸: \(actionCardTitles)")
        #expect(actionCardTitles.contains("안 고름"), "ActionCard 칸: \(actionCardTitles)")
        #expect(actionCardTitles.contains("목록용"), "ActionCard 칸: \(actionCardTitles)")
    }

    @Test("IOS-02 V21 컴포넌트와 갤러리 소스의 문자열 리터럴과 갤러리 칸 이름에 중앙점(·)이 0개다")
    func noMiddleDot() throws {
        // 대조군: 셈 방법이 문자열 안의 중앙점은 잡고 주석 안의 중앙점은 넘긴다.
        let sample = """
            let a = "가\u{00B7}나"
            // 주석 가\u{00B7}나
            let b = "\\(x.joined(separator: " "))끝"
            """
        let sampleLiterals = Self.stringLiterals(in: sample)
        #expect(Self.middleDotCount(in: sampleLiterals) == 1, "표본 리터럴: \(sampleLiterals)")

        let files = try Self.sourceFiles()
        #expect(!files.isEmpty, "소스 파일을 찾지 못했다")

        var literals: [String] = []
        var offenders: [String] = []
        for file in files {
            let source = try String(contentsOf: file, encoding: .utf8)
            let found = Self.stringLiterals(in: source)
            literals += found
            for literal in found where Self.middleDotCount(in: [literal]) > 0 {
                offenders.append("\(file.lastPathComponent): \(literal)")
            }
        }

        // 대조군: 같은 방법으로 알려진 문구를 찾는다.
        #expect(literals.contains { $0.contains("나누기") }, "\"나누기\" 리터럴을 찾지 못했다")
        #expect(literals.contains { $0.contains("오늘 해볼 것") }, "\"오늘 해볼 것\" 리터럴을 찾지 못했다")

        #expect(Self.middleDotCount(in: literals) == 0, "중앙점이 있는 문구: \(offenders)")

        let galleryText = ComponentGallery.sections.flatMap { [$0.component] + $0.cells.map(\.title) }
        #expect(!galleryText.isEmpty)
        #expect(Self.middleDotCount(in: galleryText) == 0, "중앙점이 있는 칸 이름: \(galleryText)")
    }

    // MARK: - 소스 읽기

    /// `Sources/DesignSystem/` 아래 `.swift` 파일.
    private static func sourceFiles() throws -> [URL] {
        let packageRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()  // DesignSystemTests
            .deletingLastPathComponent()  // Tests
            .deletingLastPathComponent()  // 패키지 루트
        let sources = packageRoot.appendingPathComponent("Sources/DesignSystem", isDirectory: true)
        let enumerator = try #require(FileManager.default.enumerator(at: sources, includingPropertiesForKeys: nil))
        return enumerator.compactMap { $0 as? URL }.filter { $0.pathExtension == "swift" }
    }

    private static func middleDotCount(in texts: [String]) -> Int {
        texts.reduce(0) { total, text in total + text.unicodeScalars.filter { $0 == middleDot }.count }
    }

    /// 큰따옴표 문자열 리터럴의 글자(보간 `\( )` 속 코드는 빼고, 그 안의 문자열은 따로 넣는다).
    /// `//`, `/* */` 주석은 넘긴다. `\u{…}` 이스케이프는 그 글자로 바꾼다.
    private static func stringLiterals(in source: String) -> [String] {
        var scanner = LiteralScanner(Array(source.unicodeScalars))
        scanner.scanCode(insideInterpolation: false)
        return scanner.literals
    }

    private struct LiteralScanner {
        let s: [Unicode.Scalar]
        var i = 0
        var literals: [String] = []

        init(_ scalars: [Unicode.Scalar]) { s = scalars }

        func peek(_ offset: Int = 0) -> Unicode.Scalar? {
            i + offset < s.count ? s[i + offset] : nil
        }

        mutating func scanCode(insideInterpolation: Bool) {
            var depth = 0
            while let c = peek() {
                if c == "/" && peek(1) == "/" {
                    while peek() != nil && peek() != "\n" { i += 1 }
                } else if c == "/" && peek(1) == "*" {
                    i += 2
                    while peek() != nil && !(peek() == "*" && peek(1) == "/") { i += 1 }
                    i += 2
                } else if c == "\"" {
                    let multiline = peek(1) == "\"" && peek(2) == "\""
                    i += multiline ? 3 : 1
                    scanString(multiline: multiline)
                } else if insideInterpolation && c == "(" {
                    depth += 1
                    i += 1
                } else if insideInterpolation && c == ")" {
                    i += 1
                    if depth == 0 { return }
                    depth -= 1
                } else {
                    i += 1
                }
            }
        }

        mutating func scanString(multiline: Bool) {
            var text = String.UnicodeScalarView()
            while let c = peek() {
                if c == "\\" {
                    let next = peek(1)
                    if next == "(" {
                        i += 2
                        scanCode(insideInterpolation: true)
                    } else if next == "u" && peek(2) == "{" {
                        i += 3
                        var hex = ""
                        while let h = peek(), h != "}" {
                            hex.unicodeScalars.append(h)
                            i += 1
                        }
                        i += 1
                        if let value = UInt32(hex, radix: 16), let scalar = Unicode.Scalar(value) {
                            text.append(scalar)
                        }
                    } else {
                        if let next { text.append(next) }
                        i += 2
                    }
                } else if c == "\"" && (!multiline || (peek(1) == "\"" && peek(2) == "\"")) {
                    i += multiline ? 3 : 1
                    literals.append(String(text))
                    return
                } else if !multiline && c == "\n" {
                    literals.append(String(text))
                    return
                } else {
                    text.append(c)
                    i += 1
                }
            }
            literals.append(String(text))
        }
    }
}
