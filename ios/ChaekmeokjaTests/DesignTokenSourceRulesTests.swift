import Foundation
import Testing

/// 화면 소스의 간격·모서리·글자 크기·누를 곳 크기 숫자가 DS 토큰인지 앱 소스(주석 줄 뺌)로 본다(SEO-160).
@Suite
struct DesignTokenSourceRulesTests {
    /// 숫자를 그대로 둬도 되는 곳. 파일 이름과 규칙이 잡은 글자, 그 글자가 나와도 되는 횟수.
    private struct Exception {
        let file: String
        let match: String
        let count: Int
        let reason: String
    }

    private static let layoutExceptions: [Exception] = [
        Exception(
            file: "CaptureView.swift", match: ".padding(-6", count: 1,
            reason: "셔터 바깥 테를 원 밖으로 내는 음수. 간격 토큰은 양수다"),
        Exception(
            file: "ReadingView.swift", match: ".system(size:", count: 1,
            reason: "타이머 숫자(@ScaledMetric timerSize). 글자 스타일로 못 맞추는 큰 크기"),
        Exception(
            file: "UpdateRequiredView.swift", match: ".system(size:", count: 1,
            reason: "업데이트 심볼(@ScaledMetric symbolSize). 글자 스타일로 못 맞추는 큰 크기"),
    ]

    @Test(
        "SEO-160 V1 GuideSheet·AgreementView 소스 → GuideSheet에 spacing: 10, .padding(10), spacing: 6 0번, AgreementView에 .padding(.top, 52), minWidth: 44, minHeight: 44 0번. 대조군: AgreementView에 DSSpacing.tapMin 1번 이상, 두 파일에 DSSpacing. 1번 이상"
    )
    func guideAndAgreementUseTokens() throws {
        let guide = Self.withoutCommentLines(try Self.source(named: "GuideSheet.swift", in: "Chaekmeokja/Features"))
        let agreement = Self.withoutCommentLines(
            try Self.source(named: "AgreementView.swift", in: "Chaekmeokja/Features"))

        #expect(Self.regexCount(of: #"\bspacing:\s*10\b"#, in: guide) == 0)
        #expect(Self.regexCount(of: #"\.padding\(\s*10\b"#, in: guide) == 0)
        #expect(Self.regexCount(of: #"\bspacing:\s*6\b"#, in: guide) == 0)
        #expect(Self.regexCount(of: #"\.padding\(\s*\.top\s*,\s*52\b"#, in: agreement) == 0)
        #expect(Self.regexCount(of: #"minWidth:\s*44\b"#, in: agreement) == 0)
        #expect(Self.regexCount(of: #"minHeight:\s*44\b"#, in: agreement) == 0)

        // 대조군: 같은 파일에서 토큰을 찾는다.
        #expect(Self.count(of: "DSSpacing.tapMin", in: agreement) >= 1)
        #expect(Self.count(of: "DSSpacing.", in: guide) >= 1)
        #expect(Self.count(of: "DSSpacing.", in: agreement) >= 1)
    }

    @Test(
        "SEO-160 V2 Features/ 소스의 .padding(숫자)·.padding(.가장자리, 숫자)·spacing: 숫자(0 빼고)·cornerRadius: 숫자·.system(size: → 예외 목록(CaptureView .padding(-6), ReadingView·UpdateRequiredView .system(size:) 밖 0개. 대조군: 같은 셈이 예외 3곳을 찾고, 같은 소스에서 .padding(DSSpacing. 을 찾음"
    )
    func featuresLayoutNumbersUseTokens() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features")
        #expect(files.count >= 20, "Features/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        var exceptedFound: [String: Int] = [:]
        var tokenPadding = 0
        for file in files {
            let name = file.lastPathComponent
            let source = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
            tokenPadding += Self.count(of: ".padding(DSSpacing.", in: source)
            var budget: [String: Int] = [:]
            for exception in Self.layoutExceptions where exception.file == name {
                budget[exception.match, default: 0] += exception.count
            }
            for match in Self.layoutMatches(in: source) {
                if let left = budget[match], left > 0 {
                    budget[match] = left - 1
                    exceptedFound["\(name) \(match)", default: 0] += 1
                } else {
                    offenders.append("\(name): \(match)")
                }
            }
        }
        #expect(offenders.isEmpty, "토큰이 아닌 숫자 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 셈이 예외 목록의 곳을 실제로 찾는다(예외가 헛것이 아니다).
        for exception in Self.layoutExceptions {
            #expect(
                exceptedFound["\(exception.file) \(exception.match)", default: 0] == exception.count,
                "예외 \(exception.file) \(exception.match)를 찾지 못했다 (\(exception.reason))")
        }
        #expect(tokenPadding >= 1)
    }

    @Test(
        "SEO-160 V3 Features/·App/ 소스의 .frame( 인자 → : 44 0개. 대조군: ReviewView·BookPickerSheet·AgreementView에 DSSpacing.tapMin 각각 1번 이상"
    )
    func frameTapMinUsesToken() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features") + Self.swiftFiles(in: "Chaekmeokja/App")
        #expect(files.count >= 25, "Features/·App/ 아래 .swift를 읽지 못했다: \(files.count)개")

        var offenders: [String] = []
        for file in files {
            let source = Self.withoutCommentLines(try String(contentsOf: file, encoding: .utf8))
            for match in Self.frame44Matches(in: source) {
                offenders.append("\(file.lastPathComponent): \(match)")
            }
        }
        #expect(offenders.isEmpty, "frame 인자 : 44 \(offenders.count)개: \(offenders)")

        // 대조군: 같은 파일에서 누를 곳 토큰을 찾는다.
        for name in ["ReviewView.swift", "BookPickerSheet.swift", "AgreementView.swift"] {
            let source = Self.withoutCommentLines(try Self.source(named: name, in: "Chaekmeokja/Features"))
            #expect(Self.count(of: "DSSpacing.tapMin", in: source) >= 1, "\(name)의 DSSpacing.tapMin")
        }
    }

    @Test(
        "SEO-160 V4 검사 함수 → .padding(10), .padding(.top, 52), .padding([.top, .bottom], 8), .padding(-6), spacing: 10, cornerRadius: 8, .system(size: 20), .frame(minWidth: 44, minHeight: 44)는 위반 / spacing: 0, .padding(DSSpacing.s4), .padding(.top, DSSpacing.s8), .frame(minHeight: DSSpacing.tapMin), .frame(height: isSelected ? 44 : x)는 위반 아님"
    )
    func checkerControls() {
        #expect(Self.layoutMatches(in: ".padding(10)") == [".padding(10"])
        #expect(Self.layoutMatches(in: ".padding(.top, 52)") == [".padding(.top, 52"])
        #expect(Self.layoutMatches(in: ".padding([.top, .bottom], 8)") == [".padding([.top, .bottom], 8"])
        #expect(Self.layoutMatches(in: "Circle().padding(-6)") == [".padding(-6"])
        #expect(Self.layoutMatches(in: "HStack(spacing: 10) {") == ["spacing: 10"])
        #expect(Self.layoutMatches(in: "VStack(alignment: .leading, spacing: 6) {") == ["spacing: 6"])
        #expect(Self.layoutMatches(in: ".rect(cornerRadius: 8)") == ["cornerRadius: 8"])
        #expect(Self.layoutMatches(in: ".font(.system(size: 20))") == [".system(size:"])
        #expect(Self.frame44Matches(in: ".frame(minWidth: 44, minHeight: 44, alignment: .leading)").count == 1)
        #expect(Self.frame44Matches(in: ".frame(height: 44)").count == 1)
        #expect(Self.frame44Matches(in: ".frame(\n    minHeight: 44\n)").count == 1)

        #expect(Self.layoutMatches(in: "VStack(spacing: 0) {").isEmpty)
        #expect(Self.layoutMatches(in: "HStack(alignment: .bottom, spacing: 0)").isEmpty)
        #expect(Self.layoutMatches(in: ".padding(DSSpacing.s4)").isEmpty)
        #expect(Self.layoutMatches(in: ".padding(.top, DSSpacing.s8)").isEmpty)
        #expect(Self.layoutMatches(in: ".padding()").isEmpty)
        #expect(Self.layoutMatches(in: ".lineSpacing(4)").isEmpty)
        #expect(Self.layoutMatches(in: ".rect(cornerRadius: DSRadius.md)").isEmpty)
        #expect(Self.frame44Matches(in: ".frame(minHeight: DSSpacing.tapMin)").isEmpty)
        #expect(Self.frame44Matches(in: ".frame(height: isSelected ? 44 : DSSpacing.s2 * 2 + 1)").isEmpty)
        #expect(Self.frame44Matches(in: ".frame(width: 440)").isEmpty)
    }

    /// 줄 단위 예외. 파일 이름과 줄에 든 글자, 그런 줄이 나와도 되는 횟수.
    private struct LineException {
        let file: String
        let line: String
        let count: Int
        let reason: String
    }

    private static let colorExceptions: [LineException] = [
        LineException(
            file: "SignInView.swift", line: "signInWithAppleButtonStyle(", count: 1,
            reason: "애플 로그인 버튼 스타일 enum(.white·.black)이지 색이 아님")
    ]

    private static let lineWidthExceptions: [LineException] = [
        LineException(
            file: "GuideSheet.swift", line: "lineWidth: 2)", count: 1, reason: "가이드 그림 선. 이 그림에서만 씀"),
        LineException(
            file: "GuideSheet.swift", line: "lineWidth: 2.5,", count: 2, reason: "가이드 그림 선. 이 그림에서만 씀"),
        LineException(
            file: "GuideSheet.swift", line: "lineWidth: 3,", count: 1, reason: "가이드 그림 선. 이 그림에서만 씀"),
        LineException(
            file: "GuideSheet.swift", line: "lineWidth: 3.5,", count: 1, reason: "가이드 그림 선. 이 그림에서만 씀"),
        LineException(
            file: "GuideSheet.swift", line: "lineWidth: 4,", count: 1, reason: "가이드 그림 선. 이 그림에서만 씀"),
        LineException(
            file: "CaptureView.swift", line: "lineWidth: 4)", count: 1, reason: "셔터 바깥 테. 이 한 곳에서만 씀"),
        LineException(
            file: "ReviewView.swift", line: ".overlay(Capsule().stroke(DSColor.brand, lineWidth: 1))", count: 1,
            reason: "joinButton 테두리. 머지된 REV-04 V5가 이 글자를 판정함"),
    ]

    @Test(
        "SEO-160 V9 Features/·App/ 소스(주석 뺌)의 .white·.black(단어 경계)·Color.white/black/yellow·Color(\" → 예외(SignInView signInWithAppleButtonStyle 줄) 밖 0개. 대조군: 같은 셈이 예외 줄을 찾고, CaptureView DSColor.camera·LaunchingView DSColor.launchBackground·SignInView DSColor.logoBackground·GuideSheet DSColor.highlighter를 찾음"
    )
    func featuresColorsUseTokens() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features") + Self.swiftFiles(in: "Chaekmeokja/App")
        #expect(files.count >= 25, "Features/·App/ 아래 .swift를 읽지 못했다: \(files.count)개")

        let result = try Self.lineScan(files: files, exceptions: Self.colorExceptions, matcher: Self.colorMatches)
        #expect(result.offenders.isEmpty, "토큰이 아닌 색 \(result.offenders.count)개: \(result.offenders)")

        // 대조군: 같은 셈이 예외 줄을 실제로 찾는다.
        for exception in Self.colorExceptions {
            #expect(
                result.excepted["\(exception.file) \(exception.line)", default: 0] == exception.count,
                "예외 \(exception.file) \(exception.line)를 찾지 못했다 (\(exception.reason))")
        }
        // 대조군: 같은 소스에서 새 색 토큰을 찾는다.
        let tokens = [
            ("CaptureView.swift", "DSColor.camera"), ("LaunchingView.swift", "DSColor.launchBackground"),
            ("SignInView.swift", "DSColor.logoBackground"), ("GuideSheet.swift", "DSColor.highlighter"),
        ]
        for (name, token) in tokens {
            let source = Self.withoutComments(try Self.source(named: name, in: "Chaekmeokja/Features"))
            #expect(Self.count(of: token, in: source) >= 1, "\(name)의 \(token)")
        }
    }

    @Test(
        "SEO-160 V10 Features/·App/ 소스(주석 뺌)의 lineWidth: 숫자 → 예외(GuideSheet 그림 선 2·2.5·3·3.5·4, CaptureView 셔터 테 4, ReviewView joinButton 테두리 1) 밖 0개. 대조군: 같은 셈이 예외 줄을 모두 찾고, ReviewView에 lineWidth: DSStroke.hairline, LibraryView에 lineWidth: DSStroke.regular 1번 이상"
    )
    func lineWidthUsesTokens() throws {
        let files = try Self.swiftFiles(in: "Chaekmeokja/Features") + Self.swiftFiles(in: "Chaekmeokja/App")
        #expect(files.count >= 25, "Features/·App/ 아래 .swift를 읽지 못했다: \(files.count)개")

        let result = try Self.lineScan(
            files: files, exceptions: Self.lineWidthExceptions, matcher: Self.lineWidthMatches)
        #expect(result.offenders.isEmpty, "숫자 선 두께 \(result.offenders.count)개: \(result.offenders)")

        // 대조군: 같은 셈이 예외 줄을 실제로 찾는다.
        for exception in Self.lineWidthExceptions {
            #expect(
                result.excepted["\(exception.file) \(exception.line)", default: 0] == exception.count,
                "예외 \(exception.file) \(exception.line)를 찾지 못했다 (\(exception.reason))")
        }
        // 대조군: 숫자 대신 선 두께 토큰을 쓴다.
        let review = Self.withoutComments(try Self.source(named: "ReviewView.swift", in: "Chaekmeokja/Features"))
        let library = Self.withoutComments(try Self.source(named: "LibraryView.swift", in: "Chaekmeokja/Features"))
        #expect(Self.count(of: "lineWidth: DSStroke.hairline", in: review) >= 1)
        #expect(Self.count(of: "lineWidth: DSStroke.regular", in: library) >= 1)
    }

    @Test(
        "SEO-160 V11 색·선 검사 함수 → .foregroundStyle(.white), Color.black, Color(\"X\"), Color.yellow.opacity(0.55), .background(.black.opacity(0.6)), lineWidth: 1.5, 줄 끝 주석 앞 Color(\"X\")는 위반 / .whitespaces, .whitespacesAndNewlines, DSColor.onCamera, lineWidth: DSStroke.hairline, 주석 속 Color(\"X\")는 위반 아님"
    )
    func colorAndLineCheckerControls() {
        #expect(Self.colorMatches(in: ".foregroundStyle(.white)") == [".white"])
        #expect(Self.colorMatches(in: "Color.black.ignoresSafeArea()") == ["Color.black"])
        #expect(Self.colorMatches(in: #"Color("X")"#) == [#"Color(""#])
        #expect(Self.colorMatches(in: "Color.yellow.opacity(0.55)") == ["Color.yellow"])
        #expect(Self.colorMatches(in: ".background(.black.opacity(0.6), in: .capsule)") == [".black"])
        #expect(Self.lineWidthMatches(in: "StrokeStyle(lineWidth: 1.5, dash: [5, 4])") == ["lineWidth: 1"])
        #expect(Self.colorMatches(in: Self.withoutComments(#"Color("X")  // 바탕"#)) == [#"Color(""#])
        #expect(Self.colorMatches(in: Self.withoutComments(#"Text("a//b").foregroundStyle(.white)"#)) == [".white"])

        #expect(Self.colorMatches(in: ".trimmingCharacters(in: .whitespaces)").isEmpty)
        #expect(Self.colorMatches(in: ".trimmingCharacters(in: .whitespacesAndNewlines)").isEmpty)
        #expect(Self.colorMatches(in: ".foregroundStyle(DSColor.onCamera)").isEmpty)
        #expect(Self.lineWidthMatches(in: "Capsule().stroke(DSColor.brand, lineWidth: DSStroke.hairline)").isEmpty)
        let commented = #"DSColor.launchBackground  // 시작 화면과 같은 "LaunchBackground", Color("X")"#
        #expect(Self.colorMatches(in: Self.withoutComments(commented)).isEmpty)
        #expect(Self.colorMatches(in: Self.withoutComments(#"// Color("LaunchBackground")"#)).isEmpty)
    }

    // MARK: - 색·선 검사

    /// `.white`·`.black`(단어 경계, `Color.` 앞붙이 포함), `Color.yellow`, `Color("`가 잡힌 글자.
    private static func colorMatches(in source: String) -> [String] {
        matches(of: #"(?:\bColor)?\.(?:white|black)\b|\bColor\.yellow\b|\bColor\(""#, in: source)
    }

    private static func lineWidthMatches(in source: String) -> [String] {
        matches(of: #"\blineWidth:\s*[0-9]"#, in: source)
    }

    /// 파일마다 주석을 뺀 줄을 보며 `matcher`가 잡은 곳을 모은다. 예외 글자가 든 줄은 그 횟수만큼 넘긴다.
    private static func lineScan(
        files: [URL], exceptions: [LineException], matcher: (String) -> [String]
    ) throws -> (offenders: [String], excepted: [String: Int]) {
        var offenders: [String] = []
        var excepted: [String: Int] = [:]
        for file in files {
            let name = file.lastPathComponent
            var budget: [String: Int] = [:]
            for exception in exceptions where exception.file == name {
                budget[exception.line, default: 0] += exception.count
            }
            let source = withoutComments(try String(contentsOf: file, encoding: .utf8))
            for line in source.components(separatedBy: .newlines) {
                let found = matcher(line)
                guard !found.isEmpty else { continue }
                if let key = budget.keys.sorted().first(where: { line.contains($0) && budget[$0, default: 0] > 0 }) {
                    budget[key, default: 0] -= 1
                    excepted["\(name) \(key)", default: 0] += 1
                } else {
                    offenders += found.map { "\(name): \($0) | \(line.trimmingCharacters(in: .whitespaces))" }
                }
            }
        }
        return (offenders, excepted)
    }

    /// `//`로 시작하는 줄을 빼고, 줄 끝 `//` 주석(문자열 밖)도 잘라 낸다.
    private static func withoutComments(_ source: String) -> String {
        withoutCommentLines(source).components(separatedBy: .newlines).map { line -> String in
            var inString = false
            var escaped = false
            var previous: Character?
            var index = line.startIndex
            while index < line.endIndex {
                let character = line[index]
                if inString {
                    if escaped {
                        escaped = false
                    } else if character == "\\" {
                        escaped = true
                    } else if character == "\"" {
                        inString = false
                    }
                } else if character == "\"" {
                    inString = true
                } else if character == "/" && previous == "/" {
                    return String(line[..<line.index(before: index)])
                }
                previous = inString ? nil : character
                index = line.index(after: index)
            }
            return line
        }
        .joined(separator: "\n")
    }

    // MARK: - 검사

    /// `.padding(숫자`, `.padding(.가장자리, 숫자`, `spacing: 숫자`(0 빼고), `cornerRadius: 숫자`, `.system(size:`가 잡힌 글자.
    private static func layoutMatches(in source: String) -> [String] {
        let edges = #"(?:\.[A-Za-z]+\s*,\s*|\[[^\]]*\]\s*,\s*)?"#
        let padding = matches(of: #"\.padding\(\s*"# + edges + #"-?[0-9]+(?:\.[0-9]+)?"#, in: source)
        let spacing = matches(of: #"\bspacing:\s*-?[0-9]+(?:\.[0-9]+)?"#, in: source).filter { match in
            let number = match.split(separator: ":").last.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            return Double(number) != 0
        }
        let radius = matches(of: #"\bcornerRadius:\s*-?[0-9]"#, in: source)
        let system = matches(of: #"\.system\(size:"#, in: source)
        return padding + spacing + radius + system
    }

    /// `.frame(` 호출 안에서 `: 44`가 나오는 곳.
    private static func frame44Matches(in source: String) -> [String] {
        matches(of: #"\.frame\((?:[^()]|\([^()]*\))*?:\s*44\b"#, in: source)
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

    /// `ios/` 아래 `folder`에서 이름이 `name`인 파일 하나를 읽는다.
    private static func source(named name: String, in folder: String) throws -> String {
        let found = try swiftFiles(in: folder).filter { $0.lastPathComponent == name }
        try #require(found.count == 1, "\(name)을 하나만 찾아야 한다: \(found)")
        return try String(contentsOf: found[0], encoding: .utf8)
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

    private static func regexCount(of pattern: String, in text: String) -> Int {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return -1 }
        return regex.numberOfMatches(in: text, range: NSRange(text.startIndex..., in: text))
    }

    /// 정규식이 잡은 글자들. 정규식이 틀리면 표시 글자 하나를 돌려 검사가 통과하지 않게 한다.
    private static func matches(of pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return ["<잘못된 정규식 \(pattern)>"] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { result in
            Range(result.range, in: text).map { String(text[$0]) }
        }
    }
}
